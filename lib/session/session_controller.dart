import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:ts3_protocol/ts3_protocol.dart';
import 'package:voxi/persistence/schema.dart';

import 'identity_store.dart';

/// Where the app's connection stands.
enum SessionPhase { idle, connecting, improvingIdentity, connected, failed }

/// Opens a connection to a server, bound to the callbacks of one attempt.
typedef ConnectionOpener = Future<TsConnection> Function({
  required String host,
  required int port,
  required TsIdentity identity,
  required String nickname,
  required Duration connectTimeout,
  required void Function(ConnectionState state, Object? error) onStateChange,
  required void Function(ServerView view, List<ViewEvent> changes) onViewChange,
  required void Function(String line) onLog,
  required void Function(TsCommand row) onRow,
});

/// The app's way of opening a connection: over UDP to the server's address.
Future<TsConnection> openOverUdp({
  required String host,
  required int port,
  required TsIdentity identity,
  required String nickname,
  required Duration connectTimeout,
  required void Function(ConnectionState state, Object? error) onStateChange,
  required void Function(ServerView view, List<ViewEvent> changes) onViewChange,
  required void Function(String line) onLog,
  required void Function(TsCommand row) onRow,
}) async {
  final UdpTransport transport = await UdpTransport.connect(host, port);
  return TsConnection(
    transport: transport,
    identity: identity,
    nickname: nickname,
    connectTimeout: connectTimeout,
    onStateChange: onStateChange,
    onViewChange: onViewChange,
    onLog: onLog,
    onRow: onRow,
  );
}

/// Owns the connection the app holds, from the attempt to leaving it.
///
/// The interface watches this and asks for a connection or for leaving; it
/// never holds the connection itself. Everything here is read-only towards
/// the server: the client joins, looks, and leaves.
class SessionController extends ChangeNotifier {
  SessionController({
    required this.identities,
    this.onConnected,
    ConnectionOpener? open,
  }) : _open = open ?? openOverUdp;

  final IdentityStore identities;

  /// Called with the profile that was just connected to, so the caller can
  /// note when that last happened.
  final Future<void> Function(ServerProfile profile)? onConnected;

  /// How a connection to a server is opened. The app opens one over UDP;
  /// a test puts a stand-in here that needs no network.
  final ConnectionOpener _open;

  /// The highest security level the app will compute for an identity. Each
  /// level doubles the work; on the development machine one hash takes about
  /// two microseconds, so this level is a matter of seconds.
  static const int maxIdentityLevel = 24;

  SessionPhase _phase = SessionPhase.idle;
  ConnectionState? _protocolState;
  ServerProfile? _profile;
  TsConnection? _connection;
  ServerView? _view;
  String _status = 'Not connected';
  String? _failure;
  Object? _error;

  /// What could not be done, in a sentence, when the server limits the view.
  String? _note;
  int? _listedUsers;

  /// Where the raising of the identity stands, while a server asks for a
  /// stronger one.
  int? _identityTarget;
  int? _identityReached;

  /// The connection log, kept only while the user asks for it: it names the
  /// rows a server sends and so can reveal who is online.
  final List<String> _log = <String>[];
  bool _keepLog = false;

  /// Counts connection attempts, so the callbacks of an attempt that was
  /// cancelled or replaced are ignored.
  int _attempt = 0;

  SessionPhase get phase => _phase;

  /// Where the connection itself stands once an attempt is under way, for
  /// the steps a connection goes through.
  ConnectionState? get protocolState => _protocolState;

  /// The profile being connected to, or connected to.
  ServerProfile? get profile => _profile;

  /// What the server showed, as of its latest change.
  ServerView? get view => _view;

  /// One line on what is happening.
  String get status => _status;

  /// Why the last attempt failed, in a sentence for the user.
  String? get failure => _failure;

  /// The error itself, for the log.
  Object? get error => _error;

  /// A limit of this view, such as a server that does not list the users of
  /// other channels.
  String? get note => _note;

  /// How many clients the server listed, when it answers the request.
  int? get listedUsers => _listedUsers;

  /// The security level being computed, while the identity is raised.
  int? get identityTarget => _identityTarget;

  /// The level reached so far.
  int? get identityReached => _identityReached;

  bool get keepLog => _keepLog;

  /// Whether the connection log is kept. It is off unless the user turns it
  /// on in the settings.
  set keepLog(bool value) {
    _keepLog = value;
    if (!value) _log.clear();
    notifyListeners();
  }

  /// The connection log, oldest first.
  List<String> get log => List<String>.unmodifiable(_log);

  /// Empties the connection log.
  void clearLog() {
    _log.clear();
    notifyListeners();
  }

  /// Whether the connection is up.
  bool get isConnected => _phase == SessionPhase.connected;

  /// Connects to [profile]. An attempt in progress is cancelled first.
  ///
  /// A server that refuses the identity for its low security level is
  /// answered with a stronger identity and a new attempt, up to
  /// [maxIdentityLevel].
  Future<void> connect(ServerProfile profile) async {
    final int attempt = ++_attempt;
    await _dropConnection();
    if (attempt != _attempt) return;
    _profile = profile;
    _failure = null;
    _error = null;
    _note = null;
    _listedUsers = null;
    _identityTarget = null;
    _identityReached = null;
    _view = null;
    _protocolState = null;
    _status = 'Preparing the identity…';
    _setPhase(SessionPhase.connecting);

    var identity = await identities.identity();
    if (attempt != _attempt) return;
    var level = identity.securityLevel;

    while (true) {
      _status = 'Contacting ${profile.host}:${profile.port}…';
      notifyListeners();
      final TsConnection connection;
      try {
        connection = await _open(
          host: profile.host,
          port: profile.port,
          identity: identity,
          nickname: profile.nickname,
          connectTimeout: const Duration(seconds: 20),
          onStateChange: (ConnectionState state, Object? error) {
            if (attempt != _attempt) return;
            _protocolState = state;
            _status = _stateLine(state, profile);
            if (_keepLog && error != null) _addLog('closed: $error');
            // A connection that is up and then ends, by the server or by the
            // network, is a failure the user should see.
            if (state == ConnectionState.closed &&
                _phase == SessionPhase.connected) {
              _fail('The server closed the connection.',
                  error ?? StateError('closed'));
              return;
            }
            notifyListeners();
          },
          onViewChange: (ServerView view, List<ViewEvent> changes) {
            if (attempt != _attempt) return;
            _view = view;
            notifyListeners();
          },
          onLog: _addLog,
          // Rows are named by what they carry, never by the values: those are
          // other people's details.
          onRow: (TsCommand row) =>
              _addLog('row ${row.name.isEmpty ? '(an answer)' : row.name}: '
                  '${row.params.keys.join(' ')}'),
        );
      } on Object catch (error) {
        if (attempt != _attempt) return;
        return _fail(
            'The server could not be reached: ${_reason(error)}', error);
      }
      if (attempt != _attempt) {
        await _quiet(connection.disconnect);
        return;
      }
      _connection = connection;

      try {
        final ServerView view = await connection.connect();
        // Cancelled while the server was letting this client in: the late
        // answer belongs to an attempt that is over.
        if (attempt != _attempt) {
          await _quiet(connection.disconnect);
          return;
        }
        _view = view;
      } on ServerErrorException catch (error) {
        if (attempt != _attempt) return;
        if (!error.identityRefused) {
          return _fail(
            'The server refused the connection (error ${error.id}): '
            '${error.message}.',
            error,
          );
        }
        if (level >= maxIdentityLevel) {
          return _fail(
            'This server asks for an identity of a higher security level than '
            'this version will compute (up to $maxIdentityLevel).',
            error,
          );
        }
        final int target = level < 8 ? 8 : (level < 16 ? 16 : maxIdentityLevel);
        _status = 'The server asks for a stronger identity. Raising its '
            'security level from $level to $target…';
        _identityReached = level;
        _identityTarget = target;
        _setPhase(SessionPhase.improvingIdentity);
        try {
          identity = await identities.improveTo(
            target,
            onLevel: (int reached) {
              if (attempt != _attempt) return;
              _identityReached = reached;
              _status = 'The server asks for a stronger identity. Raising '
                  'its security level: $reached of $target…';
              notifyListeners();
            },
          );
        } on Object catch (cause) {
          if (attempt != _attempt) return;
          return _fail('The identity could not be raised.', cause);
        }
        if (attempt != _attempt) return;
        level = identity.securityLevel;
        _identityTarget = null;
        _identityReached = null;
        await _dropConnection();
        _setPhase(SessionPhase.connecting);
        continue;
      } on Object catch (error) {
        if (attempt != _attempt) return;
        return _fail(_explain(error), error);
      }

      if (attempt != _attempt) {
        await connection.disconnect();
        return;
      }
      _status = 'Connected';
      _setPhase(SessionPhase.connected);
      await onConnected?.call(profile);
      await _refreshUsers(connection, attempt);
      return;
    }
  }

  /// Asks the server again for the users of all channels.
  Future<void> refreshUsers() async {
    final connection = _connection;
    if (connection == null || !isConnected) return;
    await _refreshUsers(connection, _attempt);
  }

  Future<void> _refreshUsers(TsConnection connection, int attempt) async {
    try {
      _listedUsers = await connection.refreshClients();
      _note = null;
    } on Object {
      _note = 'This server does not list the users of other channels. Only '
          'the people in the channel you joined are shown, and everyone who '
          'moves.';
    }
    if (attempt != _attempt) return;
    notifyListeners();
  }

  /// Leaves the server, or cancels an attempt in progress.
  Future<void> disconnect() async {
    ++_attempt;
    await _dropConnection();
    _profile = null;
    _view = null;
    _failure = null;
    _error = null;
    _note = null;
    _listedUsers = null;
    _status = 'Not connected';
    _setPhase(SessionPhase.idle);
  }

  /// Closes the connection, if one is open, and forgets it.
  Future<void> _dropConnection() async {
    final TsConnection? connection = _connection;
    _connection = null;
    if (connection == null) return;
    await _quiet(connection.disconnect);
  }

  /// Runs [action] and ignores that it may fail on a closed connection.
  static Future<void> _quiet(Future<void> Function() action) async {
    try {
      await action();
    } on Object {
      // It was closed already.
    }
  }

  void _setPhase(SessionPhase phase) {
    _phase = phase;
    notifyListeners();
  }

  Future<void> _fail(String message, Object error) async {
    // What is left of this attempt is of no interest any more.
    ++_attempt;
    await _dropConnection();
    _view = null;
    _failure = message;
    _error = error;
    _status = 'Not connected';
    _setPhase(SessionPhase.failed);
  }

  void _addLog(String line) {
    if (!_keepLog) return;
    _log.add(line);
    if (_log.length > 300) _log.removeAt(0);
    notifyListeners();
  }

  String _stateLine(ConnectionState state, ServerProfile profile) =>
      switch (state) {
        ConnectionState.handshake => 'Contacting ${profile.host}…',
        ConnectionState.keyExchange => 'Securing the connection…',
        ConnectionState.joining => 'Joining as ${profile.nickname}…',
        ConnectionState.syncing => 'Loading the channel list…',
        ConnectionState.ready => 'Connected',
        ConnectionState.closed => 'Closed',
        ConnectionState.idle => 'Not connected',
      };

  /// An error of the attempt, in a sentence.
  static String _explain(Object error) => switch (error) {
        ConnectionTimeoutException() =>
          'The server did not answer. Check the address and the port.',
        ConnectionStalledException() =>
          'The connection to the server broke while it was loading.',
        HandshakeException(:final String message) =>
          'A secure connection could not be made: $message',
        PuzzleTooHardException(:final int level) =>
          'The server asks for a puzzle of level $level, which is more than '
              'this version will solve.',
        NotConnectedException() =>
          'The connection was closed before it was complete.',
        SocketException(:final String message) =>
          'The network reported a problem: $message',
        _ => 'The connection failed: $error',
      };

  /// Why the server's address could not be reached.
  static String _reason(Object error) => switch (error) {
        SocketException(:final String message) => message,
        _ => '$error',
      };

  @override
  void dispose() {
    _attempt++;
    unawaited(_dropConnection());
    super.dispose();
  }
}
