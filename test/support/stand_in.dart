import 'dart:async';
import 'dart:io';

import 'package:ts3_protocol/ts3_protocol.dart';

/// A connection that needs no network and does what a test arranged.
///
/// The session controller opens its connections through [ConnectionOpener];
/// a test hands it one that returns a stand-in and keeps the callbacks the
/// controller passed, so the test can play the server.
class StandInConnection implements TsConnection {
  StandInConnection(this.onConnect);

  /// What `connect()` does: a test makes it return a view or throw. Without
  /// one, the connection answers with the stand-in's own server view.
  final Future<ServerView> Function()? onConnect;

  /// What the connection was asked to do, in order.
  final List<String> calls = <String>[];

  /// How many clients it says the server listed.
  int listed = 14;

  /// Whether the server answers the request for everyone online with an
  /// error, as a server without that command does.
  bool refuseListing = false;

  @override
  Future<ServerView> connect() {
    calls.add('connect');
    final Future<ServerView> Function()? callback = onConnect;
    return callback != null
        ? callback()
        : Future<ServerView>.value(standInView());
  }

  @override
  Future<void> disconnect() async {
    calls.add('disconnect');
  }

  @override
  Future<int> refreshClients({
    Duration timeout = const Duration(seconds: 10),
  }) async {
    calls.add('refresh');
    if (refuseListing) {
      throw const ServerErrorException(256, 'command not found');
    }
    return listed;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// An opener for tests. Every connection it opens calls [onConnect]; when
/// [unreachable] is set, opening fails before there is a connection.
class StandInOpener {
  StandInOpener({this.onConnect});

  Future<ServerView> Function()? onConnect;
  bool unreachable = false;
  bool refuseListing = false;

  /// The connections opened, oldest first.
  final List<StandInConnection> connections = <StandInConnection>[];

  /// The callbacks the controller handed to the last connection.
  late void Function(ConnectionState state, Object? error) serverState;
  late void Function(ServerView view, List<ViewEvent> changes) serverView;
  late void Function(String line) serverLog;
  late void Function(TsCommand row) serverRow;

  Future<TsConnection> open({
    required String host,
    required int port,
    required TsIdentity identity,
    required String nickname,
    required Duration connectTimeout,
    required void Function(ConnectionState state, Object? error) onStateChange,
    required void Function(ServerView view, List<ViewEvent> changes)
        onViewChange,
    required void Function(String line) onLog,
    required void Function(TsCommand row) onRow,
  }) async {
    serverState = onStateChange;
    serverView = onViewChange;
    serverLog = onLog;
    serverRow = onRow;
    if (unreachable) {
      throw const SocketException('Connection refused');
    }
    final StandInConnection connection = StandInConnection(onConnect)
      ..refuseListing = refuseListing;
    connections.add(connection);
    return connection;
  }
}

/// A view in the shape a small server sends.
ServerView standInView() => const ServerView(
      server: ServerInfo(
        name: 'Stand-in Server',
        platform: 'Linux',
        version: '1.5.6',
      ),
      ownClientId: 1,
      channels: <int, ChannelInfo>{
        1: ChannelInfo(
            id: 1, name: 'Lobby', isPermanent: true, isDefault: true),
        2: ChannelInfo(
            id: 2, name: 'Games', parentId: 1, isSemiPermanent: true),
      },
      clients: <int, ClientInfo>{
        1: ClientInfo(id: 1, nickname: 'Tester', channelId: 1),
      },
    );
