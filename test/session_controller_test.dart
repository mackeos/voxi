import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ts3_protocol/ts3_protocol.dart';
import 'package:voxi/persistence/schema.dart';
import 'package:voxi/session/identity_store.dart';
import 'package:voxi/session/session_controller.dart';

import 'support/stand_in.dart';

void main() {
  const ServerProfile profile = ServerProfile(
    id: 1,
    name: 'Fixture Server',
    host: 'example.invalid',
    port: 9987,
    nickname: 'Tester',
    isDefault: false,
    lastConnectedAt: null,
  );

  /// What the next `connect()` of a connection does; an empty list means it
  /// joins and shows [ServerView].
  late List<Future<ServerView> Function()> behaviours;
  late List<ServerProfile> connectedTo;
  late StandInOpener opener;
  late SessionController sessions;

  setUp(() {
    behaviours = <Future<ServerView> Function()>[];
    connectedTo = <ServerProfile>[];
    opener = StandInOpener(
      onConnect: () {
        if (behaviours.isEmpty) return Future<ServerView>.value(standInView());
        return behaviours.removeAt(0)();
      },
    );
    sessions = SessionController(
      identities: IdentityStore(),
      onConnected: (ServerProfile connected) async =>
          connectedTo.add(connected),
      open: opener.open,
    );
  });

  tearDown(() => sessions.dispose());

  test('before any attempt the session is idle and says so', () {
    expect(sessions.phase, SessionPhase.idle);
    expect(sessions.status, 'Not connected');
    expect(sessions.isConnected, isFalse);
    expect(sessions.view, isNull);
    expect(sessions.failure, isNull);
    expect(sessions.log, isEmpty);
  });

  test('an attempt goes through the steps of the protocol to connected',
      () async {
    // The server is slow to let this client in: the joining waits.
    final Completer<ServerView> joining = Completer<ServerView>();
    behaviours.add(() => joining.future);
    final Future<void> done = sessions.connect(profile);
    await Future<void>.delayed(Duration.zero);
    expect(sessions.phase, SessionPhase.connecting);
    // While the attempt is under way the steps arrive from the connection.
    opener.serverState(ConnectionState.handshake, null);
    expect(sessions.protocolState, ConnectionState.handshake);
    expect(sessions.status, 'Contacting example.invalid…');
    opener.serverState(ConnectionState.syncing, null);
    expect(sessions.status, 'Loading the channel list…');

    joining.complete(standInView());
    await done;
    final ServerView view = sessions.view!;
    expect(sessions.phase, SessionPhase.connected);
    expect(sessions.status, 'Connected');
    expect(sessions.profile, same(profile));
    expect(connectedTo, <ServerProfile>[profile]);
    expect(view.server!.name, 'Stand-in Server');
    // Everyone on the server was asked for, after joining.
    expect(opener.connections.single.calls, <String>['connect', 'refresh']);
    expect(sessions.listedUsers, 14);
    expect(sessions.note, isNull);
  });

  test('a server that cannot be reached is a failure in a sentence', () async {
    opener.unreachable = true;
    await sessions.connect(profile);
    expect(sessions.phase, SessionPhase.failed);
    expect(
      sessions.failure,
      'The server could not be reached: Connection refused',
    );
    expect(sessions.error, isA<SocketException>());
    expect(sessions.status, 'Not connected');
    expect(sessions.isConnected, isFalse);
    expect(connectedTo, isEmpty);
  });

  test('a problem on the network during the handshake is named as such',
      () async {
    behaviours.add(
      () async => throw const SocketException('Network is unreachable'),
    );
    await sessions.connect(profile);
    expect(sessions.phase, SessionPhase.failed);
    expect(
      sessions.failure,
      'The network reported a problem: Network is unreachable',
    );
  });

  test('a server that does not answer is said not to answer', () async {
    behaviours.add(
      () async => throw const ConnectionTimeoutException('no answer in time'),
    );
    await sessions.connect(profile);
    expect(
      sessions.failure,
      'The server did not answer. Check the address and the port.',
    );
  });

  test('the server refusing the connection is reported with its own words',
      () async {
    behaviours.add(
      () async => throw const ServerErrorException(
          332, 'insufficient client permissions'),
    );
    await sessions.connect(profile);
    expect(sessions.phase, SessionPhase.failed);
    expect(
      sessions.failure,
      'The server refused the connection (error 332): '
      'insufficient client permissions.',
    );
    // The refused connection is closed again.
    expect(opener.connections.single.calls, <String>['connect', 'disconnect']);
    expect(connectedTo, isEmpty);
  });

  test('a refused identity is raised and the connection tried again', () async {
    behaviours.addAll(<Future<ServerView> Function()>[
      () async => throw const ServerErrorException(
          519, 'could not validate client identity'),
      () async => standInView(),
    ]);
    final List<SessionPhase> phases = <SessionPhase>[];
    final List<String> statuses = <String>[];
    sessions.addListener(() {
      phases.add(sessions.phase);
      statuses.add(sessions.status);
    });
    final int before = sessions.identities.securityLevel;

    await sessions.connect(profile);
    expect(sessions.phase, SessionPhase.connected);
    expect(phases, contains(SessionPhase.improvingIdentity));
    // The user was told why, and how far the raising had come.
    expect(
      statuses.any((String line) =>
          line.contains('stronger identity') && line.contains('to 8')),
      isTrue,
    );
    expect(statuses.any((String line) => line.contains('8 of 8')), isTrue);
    expect(opener.connections, hasLength(2));
    expect(sessions.identities.securityLevel, greaterThan(before));
    expect(sessions.identities.securityLevel, greaterThanOrEqualTo(8));
    expect(sessions.identityTarget, isNull);
    expect(connectedTo, <ServerProfile>[profile]);
  });

  test('after a failure the same server can be tried again', () async {
    behaviours.add(
      () async => throw const ServerErrorException(
          332, 'insufficient client permissions'),
    );
    await sessions.connect(profile);
    expect(sessions.phase, SessionPhase.failed);

    await sessions.connect(profile);
    expect(sessions.phase, SessionPhase.connected);
    expect(sessions.failure, isNull);
    expect(opener.connections, hasLength(2));
  });

  test('connecting to another server leaves the first', () async {
    await sessions.connect(profile);
    const ServerProfile other = ServerProfile(
      id: 2,
      name: 'Other Server',
      host: 'other.invalid',
      port: 9987,
      nickname: 'Tester',
      isDefault: false,
      lastConnectedAt: null,
    );
    await sessions.connect(other);
    expect(opener.connections, hasLength(2));
    expect(opener.connections.first.calls, contains('disconnect'));
    expect(sessions.profile, same(other));
  });

  test('a connection the server ends afterwards becomes a failure', () async {
    await sessions.connect(profile);
    expect(sessions.phase, SessionPhase.connected);
    opener.serverState(ConnectionState.closed, TimeoutException('keepalive'));
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    expect(sessions.phase, SessionPhase.failed);
    expect(sessions.failure, 'The server closed the connection.');
    expect(sessions.view, isNull);
  });

  test('a server that does not list the others is said to limit the view',
      () async {
    opener.refuseListing = true;
    await sessions.connect(profile);
    expect(sessions.phase, SessionPhase.connected);
    expect(sessions.listedUsers, isNull);
    expect(
      sessions.note,
      'This server does not list the users of other channels. Only the people '
      'in the channel you joined are shown, and everyone who moves.',
    );
    // Asking again later changes nothing.
    await sessions.refreshUsers();
    expect(sessions.note, isNotNull);
    expect(opener.connections.single.calls,
        <String>['connect', 'refresh', 'refresh']);
  });

  test('refreshing asks the server again for who is online', () async {
    await sessions.connect(profile);
    await sessions.refreshUsers();
    expect(opener.connections.single.calls,
        <String>['connect', 'refresh', 'refresh']);
    // With no connection there is nothing to ask.
    await sessions.disconnect();
    await sessions.refreshUsers();
    expect(opener.connections.single.calls, hasLength(4));
  });

  test('leaving a server closes the connection and forgets the view', () async {
    await sessions.connect(profile);
    await sessions.disconnect();
    expect(sessions.phase, SessionPhase.idle);
    expect(sessions.view, isNull);
    expect(sessions.status, 'Not connected');
    expect(opener.connections.single.calls,
        <String>['connect', 'refresh', 'disconnect']);
  });

  test('cancelling an attempt goes back to idle and ignores what arrives late',
      () async {
    final Completer<ServerView> hanging = Completer<ServerView>();
    behaviours.add(() => hanging.future);
    final Future<void> attempt = sessions.connect(profile);
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    expect(sessions.phase, SessionPhase.connecting);

    await sessions.disconnect();
    expect(sessions.phase, SessionPhase.idle);
    expect(sessions.profile, isNull);

    hanging.complete(standInView());
    await attempt;
    expect(sessions.phase, SessionPhase.idle);
    expect(sessions.view, isNull);
    expect(connectedTo, isEmpty);
  });

  test('the log names what the server sends, never the values', () async {
    sessions.keepLog = true;
    await sessions.connect(profile);
    opener.serverRow(
      const TsCommand('notifycliententerview', <String, String>{
        'client_nickname': 'Someone Secret',
        'clid': '5',
      }),
    );
    opener.serverRow(const TsCommand('', <String, String>{'clid': '5'}));
    opener.serverLog('packet kept: a puzzle of level 1000');

    final List<String> lines = sessions.log;
    expect(lines, hasLength(3));
    expect(lines[0], 'row notifycliententerview: client_nickname clid');
    expect(lines[1], 'row (an answer): clid');
    expect(lines[2], 'packet kept: a puzzle of level 1000');
    expect(
      lines.any((String line) => line.contains('Someone Secret')),
      isFalse,
    );

    sessions.clearLog();
    expect(sessions.log, isEmpty);
    // Turning the log off empties it and keeps it empty.
    sessions.keepLog = false;
    opener.serverRow(const TsCommand('x', <String, String>{'a': 'b'}));
    expect(sessions.log, isEmpty);
  });

  test('nothing is logged unless the user asked for the log', () async {
    await sessions.connect(profile);
    opener.serverRow(
        const TsCommand('notifycliententerview', <String, String>{'a': 'b'}));
    expect(sessions.log, isEmpty);
    expect(sessions.keepLog, isFalse);
  });
}
