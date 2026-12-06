/// One connection to a server, from its first packet to its last.
///
/// The connection runs the handshake (see `init1.dart`), exchanges keys
/// (`crypto/session_crypto.dart`), joins with `clientinit`, and follows the
/// server's welcome sequence until the channel tree is complete. From then
/// on it keeps the tree current ([view]) and answers the server's keepalives,
/// and it acknowledges and resends the packets that need either.
///
/// It speaks only through a [Transport] and runs its timers on a
/// [Scheduler], so a test can supply a loopback and a clock it turns
/// itself.
///
/// What it does not do is speak, switch channels or send anything else
/// unasked: a connection reads what the server publishes and sends the
/// handshake, its keepalives, acknowledgements, and the commands its holder
/// asks for with [command].
library;

import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'bytes.dart';
import 'client_version.dart';
import 'command.dart';
import 'crypto/ed25519.dart';
import 'crypto/p256.dart';
import 'crypto/session_crypto.dart';
import 'errors.dart';
import 'events.dart';
import 'generation_window.dart';
import 'identity.dart';
import 'init1.dart';
import 'packet.dart';
import 'quicklz.dart';
import 'scheduler.dart';
import 'transport.dart';
import 'view.dart';
import 'view_store.dart';

/// Where a connection is.
enum ConnectionState {
  /// Not started.
  idle,

  /// The Init1 steps and the puzzle.
  handshake,

  /// `clientinitiv` is out; the server's answer is awaited.
  keyExchange,

  /// `clientinit` is out; the server's `initserver` is awaited.
  joining,

  /// The server has answered; the channel tree is arriving.
  syncing,

  /// The tree is complete and is kept current.
  ready,

  /// Ended, by either side or by a timeout. It does not start again.
  closed,
}

/// A command packet held until the packets before it arrived.
class _Held {
  _Held(this.data, this.fragmented, this.compressed, this.receivedAt);

  final Uint8List data;
  final bool fragmented;

  /// Whether the command is compressed; the first packet says so.
  final bool compressed;
  final int receivedAt;
}

/// A packet sent that the server has to acknowledge, or that is resent until
/// the handshake moves on.
class _Outgoing {
  _Outgoing({
    required this.type,
    required this.id,
    required this.generation,
    required this.header,
    required this.data,
    required this.dummy,
    required this.unencrypted,
    required this.firstSend,
    required this.lastSend,
  });

  final int type;
  final int id;
  final int generation;
  final Uint8List header;
  final Uint8List data;

  /// Whether it went out under the placeholder key. Fixed at the first send:
  /// `clientek` goes out under it and the exchange completes right after, so
  /// a resend that chose again would use a key the server cannot open.
  final bool dummy;
  final bool unencrypted;
  int firstSend;
  int lastSend;
  int nextInterval = resendBaseIntervalMillis;
}

class _PendingCommand {
  _PendingCommand(this.returnCode, this.name, this.completer);

  final int returnCode;
  final String name;
  final Completer<List<TsCommand>> completer;
  ScheduledTask? timeout;
}

const Duration pingInterval = Duration(seconds: 5);
const Duration resendLoopInterval = Duration(milliseconds: 100);
const Duration packetTimeout = Duration(seconds: 60);

/// How long a missing command packet may be waited for while later ones are
/// held; the server sends it again well within this.
const Duration commandHoleTimeout = Duration(seconds: 5);
const int resendBaseIntervalMillis = 500;
const int resendMaxIntervalMillis = 1000;
const int receiveWindowSize = 1024;

/// Window of the types that are never acknowledged: half the id space, so a
/// long run of lost packets does not move a packet across the wrap into the
/// wrong generation.
const int unackedReceiveWindowSize = 1 << 15;

/// The most bytes held in the two command queues together.
const int maxQueuedBytes = 1 << 20;

/// The most bytes one reassembled command may have.
const int maxReassembledSize = 1 << 20;

/// A puzzle above this level is solved in another isolate, so the connection
/// and the interface it serves stay responsive.
const int inlinePuzzleLimit = 50000;

/// What a connection did, for a holder that shows how it went.
class ConnectionStats {
  int sentPackets = 0;
  int receivedPackets = 0;
  int resends = 0;
  int puzzleLevel = 0;
  int puzzleMillis = 0;

  /// When the first packet went out, and when the tree was complete, in
  /// scheduler milliseconds.
  int? startedAt;
  int? readyAt;

  /// The keepalive round trip: the mean of the last few pongs, or null
  /// before the first one.
  double? roundTripMillis;

  @override
  String toString() =>
      'packets $sentPackets up / $receivedPackets down, $resends resends, '
      'puzzle level $puzzleLevel in $puzzleMillis ms';
}

class TsConnection {
  TsConnection({
    required this.transport,
    required this.identity,
    required this.nickname,
    this.version = ClientVersion.reference,
    this.serverPassword = '',
    this.defaultChannel = '',
    this.defaultChannelPassword = '',
    this.privilegeKey = '',
    this.metaData = '',
    Scheduler? scheduler,
    Random? random,
    this.connectTimeout = const Duration(seconds: 30),
    this.onStateChange,
    this.onViewChange,
    this.onLog,
    this.onRow,
  })  : _scheduler = scheduler ?? RealScheduler(),
        _random = random ?? Random.secure();

  final Transport transport;
  final TsIdentity identity;
  final String nickname;
  final ClientVersion version;
  final String serverPassword;
  final String defaultChannel;
  final String defaultChannelPassword;

  /// A privilege key (`client_default_token`), spent by the first connection
  /// that succeeds with it.
  final String privilegeKey;
  final String metaData;
  final Duration connectTimeout;

  /// Called with the new state and, when it is [ConnectionState.closed], the
  /// reason or null for a deliberate disconnect.
  final void Function(ConnectionState state, Object? error)? onStateChange;

  /// Called with the current view and what changed in it, for every change
  /// after `initserver`.
  final void Function(ServerView view, List<ViewEvent> changes)? onViewChange;

  /// Called with diagnostic lines. They never contain key material.
  final void Function(String line)? onLog;

  /// Called with every row the server sends, before the connection acts on
  /// it: for a connection log that shows what a server actually does. Unlike
  /// [onLog] it carries what the server sent about other users, such as
  /// nicknames, so it is off unless a user asks for it.
  final void Function(TsCommand command)? onRow;

  final Scheduler _scheduler;
  final Random _random;
  late final SessionCrypto _crypto = SessionCrypto(identity);
  final ViewStore _store = ViewStore();
  final ConnectionStats stats = ConnectionStats();

  StreamSubscription<Uint8List>? _subscription;
  ConnectionState _state = ConnectionState.idle;
  Object? _closeReason;

  ScheduledTask? _pingTask;
  ScheduledTask? _resendTask;
  ScheduledTask? _connectTimeoutTask;
  ScheduledTask? _goodbyeTimeout;
  int _lastMessageReceived = 0;

  /// The next packet id of each type, by [PacketTypes] value. A command
  /// starts at 1, as the reference clients do; Init1 keeps 101 for every
  /// packet, because nothing acknowledges an Init1 packet.
  final List<int> _packetIds = _initialPacketIds();
  final List<int> _generations = List.filled(9, 0);
  int _clientId = 0;

  static List<int> _initialPacketIds() {
    final ids = List<int>.filled(9, 0);
    ids[PacketTypes.command] = 1;
    ids[PacketTypes.init1] = 101;
    return ids;
  }

  final GenerationWindow _recvCommand =
      GenerationWindow(1 << 16, receiveWindowSize);
  final GenerationWindow _recvCommandLow =
      GenerationWindow(1 << 16, receiveWindowSize);
  final GenerationWindow _sendCommand =
      GenerationWindow(1 << 16, receiveWindowSize);
  final GenerationWindow _sendCommandLow =
      GenerationWindow(1 << 16, receiveWindowSize);
  final GenerationWindow _recvPing =
      GenerationWindow(1 << 16, unackedReceiveWindowSize);
  final GenerationWindow _recvPong =
      GenerationWindow(1 << 16, unackedReceiveWindowSize);
  final GenerationWindow _recvVoice =
      GenerationWindow(1 << 16, unackedReceiveWindowSize);
  final GenerationWindow _recvVoiceWhisper = GenerationWindow(
    1 << 16,
    unackedReceiveWindowSize,
  );

  final Map<int, _Held> _commandQueue = {};
  final Map<int, _Held> _commandLowQueue = {};
  int _nextCommandId = 0;
  int _nextCommandLowId = 0;
  int _queuedBytes = 0;

  final Map<int, _Outgoing> _awaitingAck = {};
  _Outgoing? _initOutgoing;

  /// The commands sent under the placeholder key, by packet id. Their
  /// acknowledgements may come under that key too, and nothing else may.
  final Set<int> _dummyCommandIds = {};

  ({Uint8List challenge, Uint8List answer})? _answeredChallenge;
  bool _solving = false;

  final Map<int, int> _pingsSent = {};
  final List<double> _roundTrips = [];

  final Completer<ServerView> _ready = Completer<ServerView>();

  final Map<int, _PendingCommand> _pendingCommands = {};
  final List<TsCommand> _bufferedRows = [];
  int _nextReturnCode = 0;

  /// Where the connection is.
  ConnectionState get state => _state;

  /// Why the connection closed, once it has; null when it was closed on
  /// purpose.
  Object? get closeReason => _closeReason;

  /// What the server has told this connection so far. Empty before
  /// `initserver`.
  ServerView get view => _store.view;

  /// This client's id on the server; 0 before the server assigned one.
  int get clientId => _clientId;

  /// Starts the connection and completes with the view once the server's
  /// channel tree has arrived. Fails with the reason if the handshake does
  /// not complete.
  Future<ServerView> connect() {
    if (_state != ConnectionState.idle) {
      return Future.error(StateError('a connection connects only once'));
    }
    _setState(ConnectionState.handshake);
    stats.startedAt = _scheduler.nowMillis;
    _lastMessageReceived = _scheduler.nowMillis;
    _subscription = transport.datagrams.listen(
      _onDatagram,
      onError: (Object error) => _fail(error),
      onDone: () =>
          _fail(const ConnectionTimeoutException('the socket closed')),
    );
    _pingTask = _armPing();
    _resendTask = _armResendLoop();
    _connectTimeoutTask = _scheduler.setTimeout(connectTimeout, () {
      _fail(
        ConnectionTimeoutException(
          'the server did not finish the handshake in ${connectTimeout.inSeconds} s',
        ),
      );
    });
    _sendInit1(
      init1ClientStep0(
        nowSeconds: DateTime.now().millisecondsSinceEpoch ~/ 1000,
        random: _random,
      ),
    );
    return _ready.future;
  }

  /// Leaves the server.
  ///
  /// A connection that holds a session says goodbye (`clientdisconnect`) and
  /// waits up to a second for the server to announce that this client left;
  /// the socket closes either way. Resolves once closed.
  Future<void> disconnect() async {
    if (_state == ConnectionState.closed) return;
    final holdsSession = _state == ConnectionState.ready ||
        (_crypto.cryptoInitComplete && _state != ConnectionState.idle);
    if (holdsSession) {
      _sendPacket(
        PacketTypes.command,
        Uint8List.fromList(
          utf8.encode(
            buildCommand('clientdisconnect', {
              'reasonid': '8',
              'reasonmsg': 'Disconnected',
            }),
          ),
        ),
        0,
      );
      final goodbye = Completer<void>();
      _goodbyeWaiter = goodbye;
      _goodbyeTimeout = _scheduler.setTimeout(const Duration(seconds: 1), () {
        if (!goodbye.isCompleted) goodbye.complete();
      });
      await goodbye.future;
    }
    _close(null);
  }

  Completer<void>? _goodbyeWaiter;

  /// Sends a command and completes with the rows that answer it.
  ///
  /// The rows are those the server sends before the `error` that closes the
  /// answer; the `error` itself becomes a [ServerErrorException] when its id
  /// is not 0. Nothing is sent unless the connection is [ConnectionState.ready].
  Future<List<TsCommand>> command(
    String name, [
    Map<String, String> params = const {},
    Duration timeout = const Duration(seconds: 10),
  ]) {
    if (_state != ConnectionState.ready) {
      return Future.error(const NotConnectedException());
    }
    if (params.containsKey('return_code')) {
      return Future.error(
          ArgumentError('a command does not carry its own return code'));
    }
    final returnCode = ++_nextReturnCode;
    final pending =
        _PendingCommand(returnCode, name, Completer<List<TsCommand>>());
    pending.timeout = _scheduler.setTimeout(timeout, () {
      if (_pendingCommands.remove(returnCode) != null &&
          !pending.completer.isCompleted) {
        pending.completer.completeError(CommandTimeoutException(name));
      }
    });
    _pendingCommands[returnCode] = pending;
    _sendPacket(
      PacketTypes.command,
      Uint8List.fromList(
        utf8.encode(
            buildCommand(name, {...params, 'return_code': '$returnCode'})),
      ),
      0,
    );
    return pending.completer.future;
  }

  /// Asks the server for everyone on it and adds them to the view.
  ///
  /// A server announces the clients of the channel this client joined, and
  /// from then on everyone who connects, moves or leaves. Who sits in the
  /// other channels is told only on request, so the connection asks once it
  /// is ready. The list is asked for with everything the view can show, such
  /// as badges, groups and countries; a server that refuses those additions
  /// is asked for the plain list, which names the id, the channel, the
  /// nickname and the type of each client. Completes with the number of
  /// clients the server listed.
  ///
  /// A server that refuses both answers with a [ServerErrorException], and
  /// the view keeps the clients that were announced.
  Future<int> refreshClients({
    Duration timeout = const Duration(seconds: 10),
  }) async {
    const additions = {
      '-uid': '',
      '-away': '',
      '-voice': '',
      '-times': '',
      '-groups': '',
      '-info': '',
      '-country': '',
      '-badges': '',
    };
    List<TsCommand> rows;
    try {
      rows = await command('clientlist', additions, timeout);
    } on ServerErrorException {
      rows = await command('clientlist', const {}, timeout);
    }
    _notifyView(_store.putClients([for (final row in rows) row.params]));
    return rows.where((row) => row.params['clid'] != null).length;
  }

  // ---- Handshake -------------------------------------------------------------

  void _sendInit1(Uint8List data) => _sendPacket(PacketTypes.init1, data, 0);

  Future<void> _handleInit1(Uint8List data) async {
    switch (respondToInit1(data)) {
      case Init1Ignored():
        return;
      case Init1RestartRequested():
        _sendInit1(
          init1ClientStep0(
            nowSeconds: DateTime.now().millisecondsSinceEpoch ~/ 1000,
            random: _random,
          ),
        );
      case Init1Reply(:final bytes):
        _sendInit1(bytes);
      case Init1ChallengeReceived(:final data, :final level):
        await _answerChallenge(data, level);
    }
  }

  Future<void> _answerChallenge(Uint8List challenge, int level) async {
    // One challenge per connection attempt: a second answer would choose a
    // new alpha behind the clientinitiv already sent. The same challenge
    // again means the server missed the answer, which is sent again as it
    // was; another one is ignored while this is being solved.
    final answered = _answeredChallenge;
    if (answered != null) {
      if (_sameBytes(answered.challenge, challenge)) {
        _sendInit1(answered.answer);
      }
      return;
    }
    if (_solving) return;
    if (level > maxChallengeLevel) {
      _fail(PuzzleTooHardException(level));
      return;
    }

    _solving = true;
    final startedAt = _scheduler.nowMillis;
    try {
      final answer = level > inlinePuzzleLimit
          ? await Isolate.run(() => solveRsaChallenge(challenge, level: level))
          : solveRsaChallenge(challenge, level: level);
      if (_state == ConnectionState.closed) return;
      stats.puzzleLevel = level;
      stats.puzzleMillis = _scheduler.nowMillis - startedAt;

      final packet = init1ClientStep4(
        serverData: challenge,
        answer: answer,
        alpha: _crypto.newAlpha(_random),
        omega: identity.publicKey,
      );
      _answeredChallenge = (
        challenge: Uint8List.fromList(challenge),
        answer: packet,
      );
      _sendInit1(packet);
      _setState(ConnectionState.keyExchange);
    } on Object catch (error) {
      _fail(error);
    } finally {
      _solving = false;
    }
  }

  /// The older path: the server answers `clientinitiv` with its own alpha
  /// and beta and its public key, and the secret is a P-256 Diffie-Hellman.
  ///
  /// The answer is called `initivexpand` in the protocol description and
  /// `clientinitiv` by some implementations; both are taken. Its alpha is the
  /// client's own, which the server echoes.
  void _onInitIv(Map<String, String> params) {
    if (_state != ConnectionState.keyExchange) return;
    _initOutgoing = null;
    _crypto.initLegacy(
      alpha: params['alpha'] ?? '',
      beta: params['beta'] ?? '',
      omega: params['omega'] ?? '',
    );
    _sendClientInit();
    _setState(ConnectionState.joining);
  }

  /// The current path: the server sends its license chain, a proof over it,
  /// and its public key. The client answers with an ephemeral key, signed
  /// with its identity, and both sides derive the same secret.
  void _onInitExpand2(Map<String, String> params) {
    if (_state != ConnectionState.keyExchange) return;
    _initOutgoing = null;
    final beta = params['beta'] ?? '';
    final ephemeral = generateEphemeralKey(_random);
    final proof = _clientEkProof(ephemeral.public, beta);
    _sendPacket(
      PacketTypes.command,
      Uint8List.fromList(
        utf8.encode(
          buildCommand('clientek', {
            'ek': encodeBase64(ephemeral.public),
            'proof': proof,
          }),
        ),
      ),
      0,
    );
    _crypto.initExpanded(
      license: params['l'] ?? '',
      omega: params['omega'] ?? '',
      proof: params['proof'] ?? '',
      beta: beta,
      ephemeralPrivate: ephemeral.private,
    );
    _sendClientInit();
    _setState(ConnectionState.joining);
  }

  /// The signature that binds the ephemeral key to this identity: ECDSA over
  /// the ephemeral public key followed by the server's beta.
  String _clientEkProof(Uint8List ephemeralPublic, String beta) {
    final toSign = Uint8List(86);
    toSign.setAll(0, ephemeralPublic);
    final betaBytes = decodeBase64(beta);
    toSign.setAll(32,
        betaBytes.sublist(0, betaBytes.length < 54 ? betaBytes.length : 54));
    return encodeBase64(p256Sign(identity.privateScalar, toSign));
  }

  void _sendClientInit() {
    final hwid =
        encodeBase64(sha1.convert(utf8.encode(identity.publicKey)).bytes);
    _sendPacket(
      PacketTypes.command,
      Uint8List.fromList(
        utf8.encode(
          buildCommand('clientinit', {
            'client_nickname': nickname,
            'client_version': version.version,
            'client_platform': version.platform,
            'client_input_hardware': '1',
            'client_output_hardware': '1',
            'client_default_channel': defaultChannel,
            'client_default_channel_password':
                hashPassword(defaultChannelPassword),
            'client_server_password': hashPassword(serverPassword),
            'client_meta_data': metaData,
            'client_version_sign': version.sign,
            'client_key_offset': '${identity.offset}',
            'client_nickname_phonetic': '',
            'client_default_token': privilegeKey,
            'hwid': hwid,
          }),
        ),
      ),
      0,
    );
  }

  void _onInitServer(Map<String, String> params) {
    if (_state != ConnectionState.joining) return;
    final clid = int.tryParse(params['aclid'] ?? '');
    if (clid == null || clid <= 0 || clid > 0xffff) {
      _fail(const HandshakeException('initserver names no valid client id'));
      return;
    }
    _clientId = clid;
    _notifyView(_store.seedServer(params, ownClientId: clid));
    _setState(ConnectionState.syncing);
  }

  void _onWelcomeComplete() {
    if (_state != ConnectionState.syncing) return;
    _bufferedRows.clear();
    stats.readyAt = _scheduler.nowMillis;
    _connectTimeoutTask?.cancel();
    _setState(ConnectionState.ready);
    if (!_ready.isCompleted) _ready.complete(_store.view);
  }

  // ---- Receiving -------------------------------------------------------------

  void _onDatagram(Uint8List raw) {
    if (_state == ConnectionState.closed) return;
    final receivedAt = _scheduler.nowMillis;
    try {
      _handleDatagram(raw, receivedAt);
    } on Object catch (error) {
      // Nothing a datagram made the connection throw may escape the socket
      // callback. During the handshake it is the connection failing; after
      // it, one bad packet does not end the session.
      if (_state != ConnectionState.ready) {
        _fail(
          error is TsException
              ? error
              : HandshakeException('a malformed packet: $error'),
        );
      } else {
        _log('dropped a packet that could not be handled: $error');
      }
    }
  }

  void _handleDatagram(Uint8List raw, int receivedAt) {
    if (raw.length < macSize + serverHeaderSize ||
        raw.length > maxDatagramSize) {
      return;
    }
    final tag = Uint8List.sublistView(raw, 0, macSize);
    final header =
        Uint8List.sublistView(raw, macSize, macSize + serverHeaderSize);
    final payload = Uint8List.sublistView(raw, macSize + serverHeaderSize);
    final id = be16(header, 0);
    final typeFlagged = header[2];
    final type = packetTypeOf(typeFlagged);

    if (type == PacketTypes.init1) {
      // Init1 belongs to the start of the handshake; once keys exist, another
      // one could only restart a session that is already set up.
      if (!_crypto.cryptoInitComplete) unawaited(_handleInit1(payload));
      return;
    }

    final generation = _generationFor(type, id);
    final opened =
        _open(type, id, generation, typeFlagged, header, payload, tag);
    if (opened == null) return;
    stats.receivedPackets++;

    // Only a packet that opened shows the server is there: anyone can send
    // datagrams that do not, and they must not keep a dead session alive.
    _lastMessageReceived = receivedAt;
    _follow(type, id);

    if (type == PacketTypes.pong && opened.data.length >= 2) {
      final acked = be16(opened.data, 0);
      final sentAt = _pingsSent.remove(acked);
      if (sentAt != null) {
        _roundTrips.add((receivedAt - sentAt).toDouble());
        if (_roundTrips.length > 10) _roundTrips.removeAt(0);
        var sum = 0.0;
        for (final sample in _roundTrips) {
          sum += sample;
        }
        stats.roundTripMillis = sum / _roundTrips.length;
      }
    }

    switch (type) {
      case PacketTypes.ping:
        _sendPacketRaw(
          PacketTypes.pong,
          u16Bytes(id),
          PacketFlags.unencrypted,
          opened.dummy,
        );
      case PacketTypes.ack:
      case PacketTypes.ackLow:
        if (opened.data.length >= 2) {
          _awaitingAck.remove(((type == PacketTypes.ack
                      ? PacketTypes.command
                      : PacketTypes.commandLow) <<
                  16) |
              be16(opened.data, 0));
          _dummyCommandIds.remove(be16(opened.data, 0));
        }
      case PacketTypes.command:
      case PacketTypes.commandLow:
        if (_acceptCommand(type, id, opened.data.length, opened.dummy)) {
          _enqueueCommand(
            type,
            id,
            opened,
            typeFlagged & PacketFlags.fragmented != 0,
            typeFlagged & PacketFlags.compressed != 0,
          );
        }
      case PacketTypes.voice:
      case PacketTypes.voiceWhisper:
      case PacketTypes.pong:
        // Voice arrives in a later milestone; a pong was handled above.
        break;
      case PacketTypes.init1:
        return;
    }
  }

  int _generationFor(int type, int id) => switch (type) {
        PacketTypes.command => _recvCommand.generationOf(id),
        PacketTypes.commandLow => _recvCommandLow.generationOf(id),
        PacketTypes.ack => _sendCommand.generationOf(id),
        PacketTypes.ackLow => _sendCommandLow.generationOf(id),
        PacketTypes.ping => _recvPing.generationOf(id),
        PacketTypes.pong => _recvPong.generationOf(id),
        PacketTypes.voice => _recvVoice.generationOf(id),
        PacketTypes.voiceWhisper => _recvVoiceWhisper.generationOf(id),
        _ => 0,
      };

  /// Follows the packet id of a type that is never acknowledged: its 16-bit
  /// id still wraps, and the wrap changes the generation used by the key.
  void _follow(int type, int id) {
    switch (type) {
      case PacketTypes.voice:
        _recvVoice.advanceAfter(id);
      case PacketTypes.voiceWhisper:
        _recvVoiceWhisper.advanceAfter(id);
      case PacketTypes.ping:
        _recvPing.advanceAfter(id);
      case PacketTypes.pong:
        _recvPong.advanceAfter(id);
    }
  }

  /// Opens a server packet, or returns null when it is dropped: a type that
  /// must be encrypted but is not, or a tag that does not match.
  ({Uint8List data, bool dummy})? _open(
    int type,
    int id,
    int generation,
    int typeFlagged,
    Uint8List header,
    Uint8List payload,
    Uint8List tag,
  ) {
    final unencrypted = typeFlagged & PacketFlags.unencrypted != 0;

    // The tag of an unencrypted packet is no secret: every plaintext ping,
    // pong and voice packet carries it. A command must therefore never be
    // taken unencrypted, or anyone on the path could forge what the server
    // says.
    if (unencrypted && !_mayBeUnencrypted(type)) return null;

    final dummy = !_crypto.cryptoInitComplete;
    try {
      return (
        data: _crypto.decrypt(
          packetType: type,
          packetId: id,
          generation: generation,
          header: header,
          ciphertext: payload,
          tag: tag,
          dummy: dummy,
          unencrypted: unencrypted,
        ),
        dummy: dummy,
      );
    } on Object {
      // Before the exchange completes only the placeholder key exists.
      if (dummy) return null;
      // The acknowledgement of a command sent under the placeholder may come
      // under the placeholder too, and is the one packet that may once the
      // keys exist. A different placeholder-keyed packet is dropped, since
      // that key is public.
      if (type == PacketTypes.ack && !unencrypted) {
        try {
          final data = _crypto.decrypt(
            packetType: type,
            packetId: id,
            generation: generation,
            header: header,
            ciphertext: payload,
            tag: tag,
            dummy: true,
            unencrypted: false,
          );
          if (data.length >= 2 && _dummyCommandIds.contains(be16(data, 0))) {
            return (data: data, dummy: true);
          }
        } on Object {
          // Not the acknowledgement of a placeholder-keyed command.
        }
      }
      // A server that receives the answer to its challenge twice answers the
      // key exchange twice, and the second answer is under the placeholder
      // again, which cannot be opened once the keys exist. Until the welcome
      // sequence ends such a packet is taken as empty, so that the packet
      // numbers keep step; its text, which anyone could write with that
      // public key, is not read.
      if ((type == PacketTypes.command || type == PacketTypes.commandLow) &&
          !unencrypted &&
          (_state == ConnectionState.joining ||
              _state == ConnectionState.syncing)) {
        try {
          _crypto.decrypt(
            packetType: type,
            packetId: id,
            generation: generation,
            header: header,
            ciphertext: payload,
            tag: tag,
            dummy: true,
            unencrypted: false,
          );
          return (data: Uint8List(0), dummy: true);
        } on Object {
          // Not under the placeholder either.
        }
      }
      return null;
    }
  }

  bool _mayBeUnencrypted(int type) => switch (type) {
        PacketTypes.voice ||
        PacketTypes.voiceWhisper ||
        PacketTypes.ping ||
        PacketTypes.pong ||
        PacketTypes.ack ||
        PacketTypes.ackLow =>
          true,
        _ => false,
      };

  /// Acknowledges a command packet and says whether to keep it.
  bool _acceptCommand(int type, int id, int length, bool dummy) {
    final window = type == PacketTypes.command ? _recvCommand : _recvCommandLow;
    final ackType =
        type == PacketTypes.command ? PacketTypes.ack : PacketTypes.ackLow;

    if (!window.contains(id)) {
      // A packet from before the window: its acknowledgement was lost and
      // the server sent it again.
      if (window.isOld(id)) _sendAck(id, ackType, dummy);
      return false;
    }
    // The packet the queue is waiting for is always taken: it is what lets
    // the queue drain. Others are dropped unacknowledged when the queues are
    // full, so the server sends them again once there is room.
    var needed =
        type == PacketTypes.command ? _nextCommandId : _nextCommandLowId;
    final queue =
        type == PacketTypes.command ? _commandQueue : _commandLowQueue;
    for (var i = 0; i < queue.length && queue.containsKey(needed); i++) {
      needed = (needed + 1) & 0xffff;
    }
    final held = queue[id]?.data.length ?? 0;
    if (id != needed && _queuedBytes - held + length > maxQueuedBytes) {
      return false;
    }

    _sendAck(id, ackType, dummy);
    return true;
  }

  void _sendAck(int packetId, int ackType, bool dummy) =>
      _sendPacketRaw(ackType, u16Bytes(packetId), 0, dummy);

  void _enqueueCommand(
    int type,
    int id,
    ({Uint8List data, bool dummy}) opened,
    bool fragmented,
    bool compressed,
  ) {
    final isCommand = type == PacketTypes.command;
    final queue = isCommand ? _commandQueue : _commandLowQueue;
    final window = isCommand ? _recvCommand : _recvCommandLow;
    _hold(
      queue,
      id,
      _Held(opened.data, fragmented, compressed, _scheduler.nowMillis),
    );

    while (true) {
      final nextId = isCommand ? _nextCommandId : _nextCommandLowId;
      final start = queue[nextId];
      if (start == null) break;
      final result = _reassemble(start, queue, nextId, window);
      if (result == null) break;
      if (isCommand) {
        _nextCommandId = result.$2;
      } else {
        _nextCommandLowId = result.$2;
      }
      final data = result.$1;
      if (data == null) {
        _log('dropped a command over the reassembly limit');
        continue;
      }
      var bytes = data;
      if (start.compressed) {
        try {
          bytes = quickLzDecompress(data);
        } on Object {
          _log('dropped a command that could not be decompressed');
          continue;
        }
      }
      _handleCommandText(utf8.decode(bytes, allowMalformed: true));
    }
  }

  void _hold(Map<int, _Held> queue, int id, _Held held) {
    _release(queue, id);
    queue[id] = held;
    _queuedBytes += held.data.length;
  }

  void _release(Map<int, _Held> queue, int id) {
    final held = queue.remove(id);
    if (held != null) _queuedBytes -= held.data.length;
  }

  /// Reassembles the command that starts at [nextId], or returns null while a
  /// packet of it is missing. The first element of the result is null when
  /// the command was dropped whole; the second is the id after the command.
  (Uint8List?, int)? _reassemble(
    _Held start,
    Map<int, _Held> queue,
    int nextId,
    GenerationWindow window,
  ) {
    if (!start.fragmented) {
      _release(queue, nextId);
      window.advance(1);
      return (start.data, (nextId + 1) & 0xffff);
    }

    final fragments = <_Held>[];
    var total = 0;
    var current = nextId;
    var startSeen = false;
    // Ends at the fragment that closes the command, or returns while one is
    // still missing.
    while (true) {
      final fragment = queue[current];
      if (fragment == null) return null;
      fragments.add(fragment);
      total += fragment.data.length;
      final fragmented = fragment.fragmented;
      if (!startSeen) {
        startSeen = true;
        if (!fragmented) break;
      } else if (fragmented) {
        break;
      }
      current = (current + 1) & 0xffff;
    }

    if (total > maxReassembledSize) {
      var after = nextId;
      for (var i = 0; i < fragments.length; i++) {
        _release(queue, after);
        window.advance(1);
        after = (after + 1) & 0xffff;
      }
      return (null, after);
    }

    final combined = Uint8List(total);
    var position = 0;
    var after = nextId;
    for (final fragment in fragments) {
      combined.setAll(position, fragment.data);
      position += fragment.data.length;
      _release(queue, after);
      window.advance(1);
      after = (after + 1) & 0xffff;
    }
    return (combined, after);
  }

  // ---- Commands --------------------------------------------------------------

  static const Set<String> _beforeKeysCommands = {
    'clientinitiv',
    'initivexpand',
    'initivexpand2',
    'error',
  };

  /// Splits reassembled command text into lines and rows and handles each.
  void _handleCommandText(String text) {
    for (final line in text.split(RegExp(r'[\0\n]'))) {
      final trimmed =
          line.endsWith('\r') ? line.substring(0, line.length - 1) : line;
      if (trimmed.isEmpty) continue;
      for (final row in splitCommandRows(trimmed)) {
        final command = parseCommand(row);
        if (command != null) _handleRow(command);
      }
    }
  }

  void _handleRow(TsCommand command) {
    onRow?.call(command);

    // Before the keys exist a packet needs only the public placeholder, so
    // anyone on the path could have sent it: nothing but the handshake's own
    // steps, and an error that may end the attempt, is taken then.
    if (!_crypto.cryptoInitComplete &&
        !_beforeKeysCommands.contains(command.name)) {
      return;
    }

    switch (command.name) {
      case '':
        if (command.params.isNotEmpty && _pendingCommands.isNotEmpty) {
          _bufferedRows.add(command);
        }
      case 'clientinitiv':
      case 'initivexpand':
        _onInitIv(command.params);
      case 'initivexpand2':
        _onInitExpand2(command.params);
      case 'initserver':
        _onInitServer(command.params);
      case 'error':
        _onError(command.params);
      case 'channellistfinished':
        _onWelcomeComplete();
      case 'channellist':
        // Only the welcome sequence's tree is taken: an answer to a command
        // of ours, if one ever asked for a channel list, is its data instead.
        if (_state == ConnectionState.syncing) {
          _notifyView(_store.putChannel(command.params));
        }
      case 'notifyclientleftview':
        final (view, events) = _store.apply(command.name, command.params);
        _notifyView((view, events));
        final waiter = _goodbyeWaiter;
        if (waiter != null && command.params['clid'] == '$_clientId') {
          if (!waiter.isCompleted) waiter.complete();
        }
      default:
        _notifyView(_store.apply(command.name, command.params));
    }
  }

  void _onError(Map<String, String> params) {
    final id = int.tryParse(params['id'] ?? '') ?? 0;
    final error = ServerErrorException(
        id, params['msg'] ?? 'unknown error', params['extra_msg'] ?? '');

    // The server closes each answer with an `error` that names the command's
    // return code; the rows since the previous `error` are that command's.
    final returnCode = int.tryParse(params['return_code'] ?? '');
    final pending =
        returnCode == null ? null : _pendingCommands.remove(returnCode);
    if (pending != null) {
      pending.timeout?.cancel();
      final rows = List<TsCommand>.of(_bufferedRows);
      _bufferedRows.clear();
      if (id == 0) {
        pending.completer.complete(rows);
      } else {
        pending.completer.completeError(error);
      }
    } else if (id != 0 && _state != ConnectionState.ready) {
      // An error nobody asked for, while the handshake is running, is the
      // server refusing the connection.
      _fail(error);
    } else {
      _bufferedRows.clear();
    }
  }

  void _notifyView((ServerView, List<ViewEvent>) update) {
    final (view, events) = update;
    if (events.isNotEmpty) onViewChange?.call(view, events);
  }

  // ---- Sending ---------------------------------------------------------------

  void _sendPacket(int type, List<int> data, int flags) {
    final dummy = !_crypto.cryptoInitComplete;
    // A payload that does not fit one datagram is split; the first and the
    // last fragment are flagged, and a command of one packet is not.
    if (data.length > maxClientPayload &&
        type != PacketTypes.voice &&
        type != PacketTypes.voiceWhisper) {
      var position = 0;
      var first = true;
      while (position < data.length) {
        final block = (data.length - position) < maxClientPayload
            ? data.length - position
            : maxClientPayload;
        final last = position + block == data.length;
        _sendPacketRaw(
          type,
          data.sublist(position, position + block),
          first != last ? flags | PacketFlags.fragmented : flags,
          dummy,
        );
        position += block;
        first = false;
      }
      return;
    }
    _sendPacketRaw(type, data, flags, dummy);
  }

  void _sendPacketRaw(int type, List<int> data, int flags, bool dummy) {
    if (_state == ConnectionState.closed) return;
    if (type == PacketTypes.command || type == PacketTypes.commandLow) {
      flags |= PacketFlags.newProtocol;
    }
    final (id, generation) = _nextPacketIdentity(type);
    final header = buildClientHeader(id, _clientId, type | flags);
    final unencrypted = flags & PacketFlags.unencrypted != 0;
    final protected = _crypto.encrypt(
      packetType: type,
      packetId: id,
      generation: generation,
      header: header,
      plaintext: data,
      dummy: dummy,
      unencrypted: unencrypted,
    );
    _write(concatBytes(
        [protected.tag.sublist(0, macSize), header, protected.ciphertext]));
    if (dummy && type == PacketTypes.command) _dummyCommandIds.add(id);

    final now = _scheduler.nowMillis;
    final outgoing = _Outgoing(
      type: type,
      id: id,
      generation: generation,
      header: header,
      data: Uint8List.fromList(data),
      dummy: dummy,
      unencrypted: unencrypted,
      firstSend: now,
      lastSend: now,
    );
    if (type == PacketTypes.init1) {
      // Each step replaces the one before; the server's answer to the last
      // step is a command, not an Init1 packet, and ends the resending.
      _initOutgoing = outgoing;
    } else if (type == PacketTypes.command || type == PacketTypes.commandLow) {
      _awaitingAck[(type << 16) | id] = outgoing;
    }
  }

  void _write(Uint8List datagram) {
    stats.sentPackets++;
    transport.send(datagram);
  }

  (int, int) _nextPacketIdentity(int type) {
    final id = _packetIds[type];
    final generation = _generations[type];
    if (type == PacketTypes.init1) return (id, generation);

    _packetIds[type] = (id + 1) & 0xffff;
    if (_packetIds[type] == 0) _generations[type] = generation + 1;

    if (type == PacketTypes.command) {
      _sendCommand.advanceToExcluded(id);
    } else if (type == PacketTypes.commandLow) {
      _sendCommandLow.advanceToExcluded(id);
    }
    return (id, generation);
  }

  // ---- Keepalive and resends -------------------------------------------------

  ScheduledTask _armPing() => _scheduler.setTimeout(pingInterval, _ping);

  void _ping() {
    if (_state == ConnectionState.closed) return;
    _pingTask = _armPing();
    if (!_crypto.cryptoInitComplete) return;
    final id = _packetIds[PacketTypes.ping];
    _pingsSent[id] = _scheduler.nowMillis;
    // A pong that never came must not pile up.
    while (_pingsSent.length > 16) {
      _pingsSent.remove(_pingsSent.keys.first);
    }
    _sendPacketRaw(PacketTypes.ping, const [], PacketFlags.unencrypted, false);
  }

  ScheduledTask _armResendLoop() =>
      _scheduler.setTimeout(resendLoopInterval, _checkResends);

  void _checkResends() {
    if (_state == ConnectionState.closed) return;
    _resendTask = _armResendLoop();
    final now = _scheduler.nowMillis;

    if (now - _lastMessageReceived > packetTimeout.inMilliseconds) {
      _fail(const ConnectionTimeoutException());
      return;
    }
    if (_hasStalledHole(_commandQueue, _nextCommandId, now) ||
        _hasStalledHole(_commandLowQueue, _nextCommandLowId, now)) {
      _fail(const ConnectionStalledException());
      return;
    }

    final init = _initOutgoing;
    if (init != null) _resend(init, now);
    for (final outgoing in _awaitingAck.values.toList()) {
      if (now - outgoing.firstSend > packetTimeout.inMilliseconds) {
        _fail(
          ConnectionTimeoutException('the server did not acknowledge a packet'),
        );
        return;
      }
      _resend(outgoing, now);
    }
  }

  /// Whether a command packet is missing from [queue] while a later one has
  /// waited for it longer than the server takes to send it again.
  bool _hasStalledHole(Map<int, _Held> queue, int nextId, int now) {
    if (queue.containsKey(nextId)) return false;
    for (final entry in queue.entries) {
      final ahead = (entry.key - nextId + 0x10000) & 0xffff;
      if (ahead < 0x8000 &&
          now - entry.value.receivedAt > commandHoleTimeout.inMilliseconds) {
        return true;
      }
    }
    return false;
  }

  void _resend(_Outgoing outgoing, int now) {
    if (now - outgoing.lastSend < outgoing.nextInterval) return;
    outgoing.lastSend = now;
    stats.resends++;
    outgoing.nextInterval = outgoing.nextInterval * 2 > resendMaxIntervalMillis
        ? resendMaxIntervalMillis
        : outgoing.nextInterval * 2;

    final protected = _crypto.encrypt(
      packetType: outgoing.type,
      packetId: outgoing.id,
      generation: outgoing.generation,
      header: outgoing.header,
      plaintext: outgoing.data,
      dummy: outgoing.dummy,
      unencrypted: outgoing.unencrypted,
    );
    _write(
      concatBytes([
        protected.tag.sublist(0, macSize),
        outgoing.header,
        protected.ciphertext,
      ]),
    );
  }

  // ---- State -----------------------------------------------------------------

  void _setState(ConnectionState state) {
    if (_state == state) return;
    _state = state;
    _log('state: ${state.name}');
    onStateChange?.call(state, null);
  }

  void _fail(Object error) {
    if (_state == ConnectionState.closed) return;
    _log('failed: $error');
    _close(error);
  }

  void _close(Object? reason) {
    if (_state == ConnectionState.closed) return;
    _closeReason = reason;
    final waiter = _goodbyeWaiter;
    if (waiter != null && !waiter.isCompleted) waiter.complete();

    _pingTask?.cancel();
    _resendTask?.cancel();
    _connectTimeoutTask?.cancel();
    _goodbyeTimeout?.cancel();
    _subscription?.cancel();

    for (final pending in _pendingCommands.values) {
      pending.timeout?.cancel();
      if (!pending.completer.isCompleted) {
        pending.completer.completeError(
          reason ?? const NotConnectedException(),
        );
      }
    }
    _pendingCommands.clear();

    _state = ConnectionState.closed;
    onStateChange?.call(ConnectionState.closed, reason);
    if (!_ready.isCompleted) {
      if (reason == null) {
        _ready.completeError(const NotConnectedException());
      } else {
        _ready.completeError(reason);
      }
    }
    transport.close().catchError((Object _) {});
  }

  void _log(String line) => onLog?.call(line);
}

/// The `key=value` form the handshake expects a password in: the base64 of
/// its SHA-1, or empty for no password. The plain text never leaves the
/// client.
String hashPassword(String password) => password.isEmpty
    ? ''
    : encodeBase64(sha1.convert(utf8.encode(password)).bytes);

/// Whether two byte strings are equal.
bool _sameBytes(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
