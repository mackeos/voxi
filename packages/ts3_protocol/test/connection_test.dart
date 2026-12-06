/// The connection against a server on the other side of a loopback.
///
/// Each test wires a [TsConnection] to a [FakeServer], which speaks the
/// protocol from the recorded packets, and steps a fake clock where time
/// matters: resends, keepalives and timeouts.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:ts3_protocol/ts3_protocol.dart';

import 'support/fake_server.dart';
import 'support/vectors.dart';

void main() {
  final reference = vectors('reference_vectors');
  final expanded = reference['expanded'] as Map<String, Object?>;
  final recordedPrivate = hex(expanded['ephemeralPrivate'] as String);
  final recordedPublic = hex(expanded['ephemeralPublic'] as String);
  final clientIdentity = TsIdentity.generate(SeededRandom(5));

  late FakeScheduler scheduler;
  late (LoopbackTransport, LoopbackTransport) pair;
  late FakeServer server;
  late TsConnection connection;
  late List<ConnectionState> states;
  late List<(ServerView, List<ViewEvent>)> changes;

  /// The bytes the client draws on the current path, in the order it draws
  /// them: four for its first packet, ten for alpha, then the key. The key is
  /// the recorded one, so the server knows the secret that follows from it.
  final drawn = Uint8List.fromList([
    ...List<int>.generate(14, (i) => 0xa0 + i),
    ...recordedPrivate,
    ...List<int>.filled(16, 0x5a),
  ]);

  /// Starts a connection to a fresh server and lets the handshake run.
  /// [beforeHandshake] may arm the server before the first answer arrives.
  Future<Future<ServerView>> start({
    Exchange exchange = Exchange.expanded,
    String legacyAnswer = 'initivexpand',
    int challengeLevel = 0,
    bool silent = false,
    void Function(FakeServer server)? beforeHandshake,
    void Function(Future<ServerView> ready)? watching,
  }) async {
    scheduler = FakeScheduler();
    pair = LoopbackTransport.pair();
    server = FakeServer(
      pair.$2,
      exchange: exchange,
      legacyAnswer: legacyAnswer,
      challengeLevel: challengeLevel,
    );
    server.ephemeralPrivate = recordedPrivate;
    if (!silent) server.start();
    beforeHandshake?.call(server);
    states = [];
    changes = [];
    connection = TsConnection(
      transport: pair.$1,
      identity: clientIdentity,
      nickname: 'Loopback Tester',
      scheduler: scheduler,
      random: ByteRandom(
        exchange == Exchange.expanded ? drawn : SeededRandom(9).bytes(64),
      ),
      onStateChange: (state, reason) => states.add(state),
      onViewChange: (view, events) => changes.add((view, events)),
    );
    final ready = connection.connect();
    // A handshake that fails during the settle would otherwise fail as an
    // error nobody was waiting for.
    watching?.call(ready);
    await pumpEventQueue();
    return ready;
  }

  /// Lets everything in flight arrive.
  Future<void> settle() => pumpEventQueue();

  /// Brings a connection to `ready` with the default welcome sequence.
  Future<void> join({
    void Function(FakeServer server)? beforeHandshake,
  }) async {
    await (await start(beforeHandshake: beforeHandshake));
  }

  /// The events the connection reported since the welcome sequence.
  List<ViewEvent> eventsSince(int change) =>
      changes.skip(change).expand((change) => change.$2).toList();

  tearDown(() async {
    await server.stop();
    await pair.$1.close();
    await pair.$2.close();
  });

  group('the handshake over a loopback', () {
    test('the current path reaches ready with the server\'s tree', () async {
      final view = await (await start());

      expect(states, [
        ConnectionState.handshake,
        ConnectionState.keyExchange,
        ConnectionState.joining,
        ConnectionState.syncing,
        ConnectionState.ready,
      ]);
      expect(connection.state, ConnectionState.ready);
      expect(connection.clientId, 12);
      expect(view.ownClientId, 12);
      expect(view.server!.name, 'Loopback Server');
      expect(view.server!.maxClients, 32);
      expect(view.server!.country, 'DE');
      expect(view.channels.keys, containsAll([1, 2, 3]));
      expect(view.channels[2]!.name, 'Gaming Room');
      expect(view.channels[3]!.name, '[spacer]─────');
      expect(view.channels[1]!.topic, 'Welcome back');
      expect(view.rootChannels, [1]);

      // What the client said, in order, and what its key was.
      expect(
        server.commands.map((command) => command.name),
        ['clientinitiv', 'clientek', 'clientinit'],
      );
      expect(server.clientEk, encodeBase64(recordedPublic));
      expect(server.clientOmega, clientIdentity.publicKey);
      final started = server.commands.first;
      expect(decodeBase64(started.params['alpha']!), hasLength(10));
      expect(started.params['ot'], '1');
      final init = server.commands.last;
      expect(init.params['client_nickname'], 'Loopback Tester');
      expect(init.params['client_platform'], 'Windows');
      expect(init.params['client_version'], startsWith('3.'));
      expect(init.params['client_version_sign'], isNotEmpty);
      expect(init.params['hwid'], isNotEmpty);
      expect(init.params['client_key_offset'], isNotEmpty);

      // Every command packet of the server was acknowledged, once.
      expect(server.commandAcks, {
        for (var id = 0; id < 6; id++) id: 1,
      });
      expect(server.init1Steps, [0, 1, 2, 3]);
      expect(server.problems, isEmpty);
      expect(connection.stats.puzzleLevel, 0);
      expect(connection.closeReason, isNull);
    });

    test('the older path reaches ready when the answer is initivexpand',
        () async {
      final view = await (await start(exchange: Exchange.legacy));

      expect(connection.state, ConnectionState.ready);
      expect(view.server!.name, 'Loopback Server');
      expect(
        server.commands.map((command) => command.name),
        ['clientinitiv', 'clientinit'],
      );
      expect(server.commandAcks, hasLength(6));
      expect(server.problems, isEmpty);
    });

    test('the older path also takes the answer named clientinitiv', () async {
      final view = await (await start(
        exchange: Exchange.legacy,
        legacyAnswer: 'clientinitiv',
      ));

      expect(connection.state, ConnectionState.ready);
      expect(view.channels, hasLength(3));
      expect(server.problems, isEmpty);
    });

    test('a puzzle of level one is solved and reported', () async {
      await (await start(challengeLevel: 1));

      expect(connection.state, ConnectionState.ready);
      expect(connection.stats.puzzleLevel, 1);
      expect(server.problems, isEmpty);
    });

    test('an answer the server loses is sent again', () async {
      final ready = await start(
        beforeHandshake: (server) => server.loseStep4Once(),
      );
      expect(connection.state, ConnectionState.keyExchange);
      // The lost answer counts as received; nothing came back for it.
      expect(server.step4Received, 1);

      scheduler.elapse(const Duration(milliseconds: 499));
      await settle();
      expect(server.step4Received, 1);

      scheduler.elapse(const Duration(milliseconds: 1));
      await settle();
      await ready;
      expect(server.step4Received, 2);
      expect(connection.state, ConnectionState.ready);
      expect(connection.stats.resends, 1);
      expect(server.problems, isEmpty);
    });

    test('a challenge repeated is answered with the same packet', () async {
      final ready = await start(
        beforeHandshake: (server) => server.repeatChallenge = true,
      );
      await ready;

      expect(server.step4Received, 2);
      expect(connection.state, ConnectionState.ready);
      expect(server.problems, isEmpty);
    });

    test('an error instead of the key exchange fails the connection', () async {
      await start(
        beforeHandshake: (server) =>
            server.refusal = r'error id=256 msg=not\swelcome',
        watching: (ready) => expectLater(
          ready,
          throwsA(isA<ServerErrorException>().having((e) => e.id, 'id', 256)),
        ),
      );
      expect(connection.state, ConnectionState.closed);
      expect(states.last, ConnectionState.closed);
      expect(connection.closeReason, isA<ServerErrorException>());
      expect(server.commands.map((command) => command.name), ['clientinitiv']);
    });

    test('a server that never answers ends the attempt', () async {
      final ready = await start(silent: true);
      expect(connection.state, ConnectionState.handshake);

      final failing = expectLater(
        ready,
        throwsA(isA<ConnectionTimeoutException>()),
      );
      scheduler.elapse(const Duration(seconds: 29));
      expect(connection.state, ConnectionState.handshake);
      scheduler.elapse(const Duration(seconds: 1));
      await failing;

      expect(connection.state, ConnectionState.closed);
      expect(connection.closeReason, isA<ConnectionTimeoutException>());
    });

    test('a command is refused before the connection is ready', () async {
      final ready = await start(silent: true);
      final failing = expectLater(ready, throwsA(anything));

      await expectLater(
        connection.command('whoami'),
        throwsA(isA<NotConnectedException>()),
      );

      await connection.disconnect();
      await failing;
      expect(connection.state, ConnectionState.closed);
    });
  });

  group('once the connection is ready', () {
    test('the clients announced after the tree arrive as events', () async {
      await join();

      final clients = connection.view.clients;
      expect(clients.keys, containsAll([12, 13]));
      expect(clients[12]!.nickname, 'Loopback Me');
      expect(clients[12]!.serverGroupIds, [6, 7]);
      expect(clients[12]!.channelGroupId, 8);
      // A vertical bar is the row separator, so it arrives escaped.
      expect(clients[13]!.nickname, 'Guest|1');
      expect(clients[13]!.isChannelCommander, isTrue);
      expect(clients[13]!.country, 'DE');
      expect(
        changes.expand((change) => change.$2).whereType<ClientEntered>(),
        hasLength(2),
      );
      expect(server.problems, isEmpty);
    });

    test('a command is answered with its rows and the error that closes it',
        () async {
      await join();
      // An answer is made of rows that carry no name, as a server sends them.
      server.onCommand = (server, command) {
        if (command.name != 'whoami') return;
        server.sendCommand(r'clid=12 cid=1 client_nickname=Loopback\sMe');
        server.sendCommand(
          'error id=0 msg=ok return_code=${command.params['return_code']}',
        );
      };

      final rows = await connection.command('whoami');
      expect(rows, hasLength(1));
      expect(rows.single.name, isEmpty);
      expect(rows.single.params['client_nickname'], 'Loopback Me');
      expect(server.commands.last.params['return_code'], '1');

      // The next command asks to be told apart by another number.
      await connection.command('whoami');
      expect(server.commands.last.params['return_code'], '2');
    });

    test('an error answering a command fails it', () async {
      await join();
      server.onCommand = (server, _) => server.sendCommand(
            r'error id=512 msg=invalid\sparameter\sname return_code=1',
          );

      await expectLater(
        connection.command('whoami'),
        throwsA(
          isA<ServerErrorException>()
              .having((e) => e.id, 'id', 512)
              .having((e) => e.message, 'message', 'invalid parameter name'),
        ),
      );
    });

    test('a command nobody answers times out', () async {
      await join();
      server.onCommand = FakeServer.ignore;

      final failing = expectLater(
        connection.command('whoami'),
        throwsA(
          isA<CommandTimeoutException>()
              .having((e) => e.command, 'command', 'whoami'),
        ),
      );
      scheduler.elapse(const Duration(seconds: 10));
      await failing;

      // The connection itself stays up.
      expect(connection.state, ConnectionState.ready);
    });

    test('a pending command fails when the connection closes', () async {
      await join();
      server.onCommand = FakeServer.ignore;
      final failing = expectLater(
        connection.command('whoami'),
        throwsA(isA<NotConnectedException>()),
      );

      // The server does not confirm the goodbye; the client gives up on it.
      final leaving = connection.disconnect();
      await settle();
      scheduler.elapse(const Duration(seconds: 1));
      await leaving;
      await failing;
    });

    test('the client\'s keepalive is answered and measured', () async {
      await join();

      scheduler.elapse(const Duration(seconds: 5));
      await settle();

      expect(server.pingsReceived, hasLength(1));
      expect(connection.stats.roundTripMillis, 0);
      expect(server.problems, isEmpty);
    });

    test('the server\'s keepalive is answered', () async {
      await join();

      final id = server.sendPing();
      await settle();

      expect(server.pongsReceived, [id]);
      expect(server.problems, isEmpty);
    });
  });

  group('who else is on the server', () {
    // What a plain list says of a client in another channel.
    const elsewhere =
        r'clid=21 cid=2 client_database_id=30 client_nickname=Far\sAway '
        r'client_type=0';

    void answerWith(FakeServer server, TsCommand command, List<String> rows) {
      for (final row in rows) {
        server.sendCommand(row);
      }
      server.sendCommand(
        'error id=0 msg=ok return_code=${command.params['return_code']}',
      );
    }

    test('the clients of other channels are asked for and added', () async {
      await join();
      server.onCommand = (server, command) => answerWith(server, command, [
            elsewhere,
            r'clid=22 cid=3 client_database_id=31 client_nickname=Quiet '
                r'client_type=0 client_badges=overlord=1 client_country=DE '
                r'client_servergroups=6,9 client_away=1 '
                r'client_away_message=Back\ssoon',
          ]);
      final before = changes.length;

      final listed = await connection.refreshClients();

      expect(listed, 2);
      final view = connection.view;
      final far = view.clients[21]!;
      expect(far.channelId, 2);
      expect(far.nickname, 'Far Away');
      expect(far.databaseId, 30);
      final quiet = view.clients[22]!;
      expect(quiet.channelId, 3);
      expect(quiet.badges, 'overlord=1');
      expect(quiet.country, 'DE');
      expect(quiet.serverGroupIds, [6, 9]);
      expect(quiet.away, isTrue);
      expect(quiet.awayMessage, 'Back soon');
      expect(view.clientsIn(2).map((client) => client.id), [13, 21]);
      expect(eventsSince(before), [
        isA<ClientEntered>().having((e) => e.client.id, 'id', 21),
        isA<ClientEntered>().having((e) => e.client.id, 'id', 22),
      ]);
      expect(server.problems, isEmpty);
    });

    test('everything the view can show is asked for first', () async {
      await join();
      server.onCommand = (server, command) => answerWith(server, command, []);

      await connection.refreshClients();

      // The options come between the name and the return code.
      final asked = server.commands[3];
      expect(asked.name, 'clientlist');
      expect(asked.params.keys.toSet(), {
        '-uid',
        '-away',
        '-voice',
        '-times',
        '-groups',
        '-info',
        '-country',
        '-badges',
        'return_code',
      });
      expect(asked.params['return_code'], '1');
    });

    test('a server that refuses the additions gets asked for the plain list',
        () async {
      await join();
      server.onCommand = (server, command) {
        if (command.params.containsKey('-badges')) {
          server.sendCommand(
            'error id=512 msg=invalid\\sparameter '
            'return_code=${command.params['return_code']}',
          );
          return;
        }
        answerWith(server, command, [elsewhere]);
      };

      expect(await connection.refreshClients(), 1);

      final asked = server.commands.skip(3).toList();
      expect(
          asked.map((command) => command.name), ['clientlist', 'clientlist']);
      expect(asked.map((command) => command.params['return_code']), ['1', '2']);
      expect(connection.view.clients[21]!.nickname, 'Far Away');
    });

    test('a listed client the view knows keeps what the list leaves out',
        () async {
      await join();
      // The plain list places the guest in another channel than the
      // announcement did.
      server.onCommand = (server, command) => answerWith(server, command, [
            r'clid=13 cid=3 client_database_id=20 '
                r'client_nickname=Guest\p1 client_type=0',
          ]);
      final before = changes.length;

      await connection.refreshClients();

      final guest = connection.view.clients[13]!;
      expect(guest.channelId, 3);
      // Said by the announcement and not by the list.
      expect(guest.isChannelCommander, isTrue);
      expect(guest.country, 'DE');
      expect(eventsSince(before), [
        isA<ClientUpdated>().having((e) => e.client.channelId, 'channel', 3),
      ]);
    });

    test('a server that refuses the list leaves the view as it was', () async {
      await join();
      server.onCommand = (server, command) => server.sendCommand(
            'error id=256 msg=command\\snot\\sfound '
            'return_code=${command.params['return_code']}',
          );
      final before = connection.view;

      await expectLater(
        connection.refreshClients(),
        throwsA(
          isA<ServerErrorException>().having((e) => e.id, 'id', 256),
        ),
      );

      expect(connection.view, same(before));
      expect(connection.view.clients.keys, [12, 13]);
    });

    test('the list is not asked for before the connection is ready', () async {
      final ready = await start(silent: true);
      final failing = expectLater(ready, throwsA(anything));

      await expectLater(
        connection.refreshClients(),
        throwsA(isA<NotConnectedException>()),
      );

      await connection.disconnect();
      await failing;
    });
  });

  group('what arrives', () {
    test('a command packet that is lost is sent again', () async {
      await join();
      server.onCommand = (server, command) {
        if (command.name != 'whoami') return;
        server.sendCommand(r'clid=12 cid=1');
        server.sendCommand(
          'error id=0 msg=ok return_code=${command.params['return_code']}',
        );
      };
      server.dropNext(PacketTypes.command);

      final answer = connection.command('whoami');
      await settle();
      expect(server.dropped, [PacketTypes.command]);
      expect(server.commands.where((c) => c.name == 'whoami'), isEmpty);

      scheduler.elapse(const Duration(milliseconds: 500));
      await settle();
      final rows = await answer;

      expect(rows.single.name, isEmpty);
      expect(server.commands.where((c) => c.name == 'whoami'), hasLength(1));
      expect(connection.stats.resends, 1);
    });

    test('a server packet that comes twice is acknowledged again, taken once',
        () async {
      await join();
      final before = changes.length;
      server.sendCommand(
        r'notifychannelcreated cid=4 cpid=1 channel_order=3 channel_name=New\sRoom',
      );
      final datagram = server.sent.last;
      server.resend(datagram);
      await settle();

      expect(connection.view.channels[4]!.name, 'New Room');
      expect(
        eventsSince(before).whereType<ChannelAdded>().toList(),
        hasLength(1),
      );
      expect(server.commandAcks[be16(datagram, macSize)], 2);
      expect(server.problems, isEmpty);
    });

    test('a packet that arrives early waits for the one before it', () async {
      await join();
      final before = changes.length;
      server.holdNext();
      server.sendCommand(
        r'notifychannelcreated cid=5 cpid=1 channel_order=4 channel_name=First',
      );
      server.sendCommand(r'notifychanneledited cid=5 channel_name=Second');
      expect(server.held, hasLength(1));

      await settle();
      expect(connection.view.channels.containsKey(5), isFalse);

      server.release();
      await settle();

      expect(connection.view.channels[5]!.name, 'Second');
      final events = eventsSince(before);
      expect(events.whereType<ChannelAdded>().toList(), hasLength(1));
      expect(events.whereType<ChannelChanged>().toList(), hasLength(1));
      expect(server.problems, isEmpty);
    });

    test('a gap that is never filled ends the connection', () async {
      await join();
      server.holdNext();
      server.sendCommand(
        r'notifychannelcreated cid=6 cpid=1 channel_order=5 channel_name=Lost',
      );
      server.sendCommand(
        r'notifychannelcreated cid=7 cpid=1 channel_order=6 channel_name=Kept',
      );
      await settle();
      expect(connection.state, ConnectionState.ready);

      scheduler.elapse(const Duration(milliseconds: 5200));
      await settle();

      expect(connection.state, ConnectionState.closed);
      expect(connection.closeReason, isA<ConnectionStalledException>());
      expect(connection.view.channels.containsKey(7), isFalse);
    });

    test('a command sent in pieces is put together', () async {
      await join();
      final topic = 'x' * 600;
      server.sendBytes(
        utf8.encode(
          'notifychannelcreated cid=8 cpid=1 channel_order=7 '
          'channel_name=Big channel_topic=$topic',
        ),
        fragmentSize: 200,
      );
      await settle();

      expect(connection.view.channels[8]!.name, 'Big');
      expect(connection.view.channels[8]!.topic, topic);
      expect(server.problems, isEmpty);
    });

    test('a compressed command is unpacked, in pieces or not', () async {
      final blocks = vectors('quicklz_vectors') as List<Object?>;
      final block = blocks.first as Map<String, Object?>;
      expect(block['name'], 'a channel list of 60 rows');
      await join(
        beforeHandshake: (server) => server.onCommand = (server, command) {
          if (command.name == 'clientek') {
            server.clientEk = command.params['ek'];
            return;
          }
          if (command.name != 'clientinit') return;
          server.sendCommand(FakeServer.initServer);
          server.sendBytes(
            hex(block['blockHex'] as String),
            fragmentSize: 400,
            compressed: true,
          );
          server.sendCommand('channellistfinished');
        },
      );

      expect(connection.state, ConnectionState.ready);
      expect(connection.view.channels, hasLength(60));
      expect(server.problems, isEmpty);
    });

    test('a packet that does not authenticate is dropped, not fatal', () async {
      await join();
      // The server builds the packet but keeps it; only the altered copy goes.
      server.holdNext();
      server.sendCommand(
        r'notifychannelcreated cid=9 cpid=1 channel_order=8 channel_name=Altered',
      );
      final altered = Uint8List.fromList(server.held.removeLast());
      altered[altered.length - 1] ^= 0x01;
      server.resend(altered);
      await settle();

      expect(connection.view.channels.containsKey(9), isFalse);
      expect(connection.state, ConnectionState.ready);
    });

    test('a command that claims to need no key is refused', () async {
      await join();
      server.sendUnencryptedCommand(
        r'notifychannelcreated cid=10 cpid=1 channel_order=9 channel_name=Unkeyed',
      );
      await settle();

      expect(connection.view.channels.containsKey(10), isFalse);
      expect(connection.state, ConnectionState.ready);
    });
  });

  group('leaving', () {
    test('the client says goodbye and closes once the server confirms it',
        () async {
      await join();
      server.onCommand = (server, command) {
        if (command.name == 'clientdisconnect') {
          server
              .sendCommand('notifyclientleftview clid=12 cfid=1300 reasonid=8');
        }
      };

      final leaving = connection.disconnect();
      await settle();
      final goodbye = server.commands.last;
      expect(goodbye.name, 'clientdisconnect');
      expect(goodbye.params['reasonid'], '8');

      await leaving;
      expect(connection.state, ConnectionState.closed);
      expect(connection.closeReason, isNull);
      expect(states.last, ConnectionState.closed);
    });

    test('the client closes anyway when the server stays silent', () async {
      await join();

      final leaving = connection.disconnect();
      await settle();
      expect(connection.state, ConnectionState.ready);

      scheduler.elapse(const Duration(seconds: 1));
      await leaving;

      expect(connection.state, ConnectionState.closed);
      expect(server.commands.last.name, 'clientdisconnect');
    });
  });
}
