import 'package:flutter_test/flutter_test.dart';
import 'package:ts3_protocol/ts3_protocol.dart';
import 'package:voxi/domain/badges.dart';
import 'package:voxi/domain/server_tree.dart';

/// The tree as it is read from what the connection knows, in the shape a real
/// server sends: spacers without numbers, a query client, badges with the
/// value `0`, and groups the server has not described.
void main() {
  const GroupInfo admins = GroupInfo(id: 6, name: 'Server Admin');
  const GroupInfo guests = GroupInfo(id: 7, name: 'Guest');
  const GroupInfo channelGuest = GroupInfo(id: 8, name: 'Channel Guest');

  ServerView liveView() => const ServerView(
        server: ServerInfo(
          name: 'Live Shape',
          platform: 'Linux',
          version: '1.5.6',
          maxClients: 32,
          country: 'DE',
        ),
        ownClientId: 12,
        channels: <int, ChannelInfo>{
          1: ChannelInfo(
            id: 1,
            name: 'Lobby',
            isPermanent: true,
            isDefault: true,
            topic: 'Welcome here',
          ),
          2: ChannelInfo(id: 2, name: '[rspacer]see you', isPermanent: true),
          3: ChannelInfo(
            id: 3,
            name: 'Games',
            parentId: 1,
            isSemiPermanent: true,
            maxClients: 8,
            neededTalkPower: 10,
            iconId: 400,
          ),
        },
        clients: <int, ClientInfo>{
          12: ClientInfo(
            id: 12,
            nickname: 'Me',
            channelId: 1,
            country: 'DE',
            badges: 'Overwolf=0',
            serverGroupIds: <int>[7],
            channelGroupId: 8,
          ),
          13: ClientInfo(
            id: 13,
            nickname: 'Nova',
            channelId: 3,
            country: 'GB',
            badges: 'Overwolf=1',
            serverGroupIds: <int>[6, 7, 9],
            channelGroupId: 8,
            talkPower: 50,
            idleTime: 60000,
            isChannelCommander: true,
          ),
          14: ClientInfo(
              id: 14, nickname: 'serveradmin', channelId: 1, isQuery: true),
          15: ClientInfo(
            id: 15,
            nickname: 'Quiet',
            channelId: 3,
            inputMuted: true,
            outputOnlyMuted: true,
          ),
        },
        serverGroups: <int, GroupInfo>{6: admins, 7: guests},
        channelGroups: <int, GroupInfo>{8: channelGuest},
      );

  test('what the server says about itself is carried over', () {
    final ServerTree tree = ServerTree.fromView(liveView());
    expect(tree.serverName, 'Live Shape');
    expect(tree.serverVersion, '1.5.6');
    expect(tree.platform, 'Linux');
    expect(tree.ownChannelId, 1);
  });

  test('the hierarchy and the order come from the view', () {
    final ServerTree tree = ServerTree.fromView(liveView());
    expect(tree.roots.map((ChannelNode node) => node.id), <String>['1', '2']);
    final ChannelNode lobby = tree.roots.first;
    expect(lobby.children.map((ChannelNode node) => node.id), <String>['3']);
    expect(lobby.topic, 'Welcome here');
    expect(lobby.isDefault, isTrue);
    // No limit set: none is invented.
    expect(lobby.userLimit, isNull);
  });

  test('a spacer is still a channel, named as the server names it', () {
    final ServerTree tree = ServerTree.fromView(liveView());
    final ChannelNode spacer = tree.roots[1];
    expect(spacer.name, '[rspacer]see you');
    expect(spacer.isSpacer, isTrue);
    expect(spacer.type, ChannelType.permanent);
  });

  test('a server query connection is not a person', () {
    final ServerTree tree = ServerTree.fromView(liveView());
    final List<String> inLobby =
        tree.roots.first.users.map((UserEntry user) => user.id).toList();
    expect(inLobby, <String>['12']);
    // Three people, the query connection left out.
    expect(tree.clientCount, 3);
  });

  test('people are listed in the order of their id, with what the server told',
      () {
    final ServerTree tree = ServerTree.fromView(liveView());
    final ChannelNode games = tree.roots.first.children.single;
    expect(games.type, ChannelType.semiPermanent);
    expect(games.userLimit, 8);
    expect(games.neededTalkPower, 10);
    expect(games.iconId, 400);

    expect(games.users.map((UserEntry user) => user.name),
        <String>['Nova', 'Quiet']);
    final UserEntry nova = games.users.first;
    expect(nova.country, 'GB');
    // A badge with the value 0 is kept in the model and not shown.
    expect(nova.badges, hasLength(1));
    expect(nova.shownBadges.map((ClientBadge badge) => badge.name),
        <String>['Overwolf']);
    // A group the server has not described is left out; the rest keep order.
    expect(nova.serverGroups, <String>['Server Admin', 'Guest']);
    expect(nova.channelGroup, 'Channel Guest');
    expect(nova.talkPower, 50);
    expect(nova.idleMillis, 60000);
    expect(nova.isChannelCommander, isTrue);
    expect(nova.isSelf, isFalse);

    final UserEntry quiet = games.users.last;
    expect(quiet.inputMuted, isTrue);
    expect(quiet.mutedByChannel, isTrue);
    expect(quiet.outputMuted, isFalse);
  });

  test('this client knows itself', () {
    final ServerTree tree = ServerTree.fromView(liveView());
    final UserEntry me = tree.roots.first.users.single;
    expect(me.isSelf, isTrue);
    expect(me.shownBadges, isEmpty);
    expect(me.serverGroups, <String>['Guest']);
  });

  test('a view without a server and without channels gives an empty tree', () {
    final ServerTree tree = ServerTree.fromView(ServerView.empty);
    expect(tree.serverName, isEmpty);
    expect(tree.roots, isEmpty);
    expect(tree.clientCount, 0);
    expect(tree.ownChannelId, isNull);
  });
}
