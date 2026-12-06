/// The view of a server: what the welcome sequence and the notifications
/// make of it.
library;

import 'package:test/test.dart';
import 'package:ts3_protocol/ts3_protocol.dart';

void main() {
  late ViewStore store;

  setUp(() {
    store = ViewStore();
  });

  Map<String, String> channel(int id, int parent, int order, String name,
      {bool permanent = true}) {
    return {
      'cid': '$id',
      'cpid': '$parent',
      'channel_order': '$order',
      'channel_name': name,
      'channel_flag_permanent': permanent ? '1' : '0',
    };
  }

  group('the welcome sequence', () {
    test('starts empty', () {
      expect(store.view.server, isNull);
      expect(store.view.ownClientId, 0);
      expect(store.view.channels, isEmpty);
      expect(store.view.revision, 0);
    });

    test('initserver names the server and this client', () {
      // The store receives what parseCommand produced, so names are plain.
      final (view, events) = store.seedServer({
        'virtualserver_name': 'Voice Lobby',
        'virtualserver_platform': 'Linux',
        'virtualserver_version': '3.13.7',
        'virtualserver_unique_identifier': 'abc=',
        'virtualserver_maxclients': '32',
        'virtualserver_icon_id': '100',
        'aclid': '7',
      }, ownClientId: 7);

      expect(view.server!.name, 'Voice Lobby');
      expect(view.server!.platform, 'Linux');
      expect(view.server!.iconId, 100);
      expect(view.server!.maxClients, 32);
      expect(view.ownClientId, 7);
      expect(events, [isA<ServerUpdated>()]);
      expect(view.revision, 1);
    });

    test('the values of a row arrive unescaped', () {
      final row = parseCommand(r'channellist cid=1 channel_name=Lobby\s#1')!;
      store.putChannel(row.params);
      expect(store.view.channel(1)!.name, 'Lobby #1');
    });

    test('the channel list builds the tree in the server\'s order', () {
      store.seedServer({'virtualserver_name': 'S'}, ownClientId: 1);
      // Ids are out of order on purpose: the order is a linked list.
      store.putChannel(channel(10, 0, 0, 'Lobby'));
      store.putChannel(channel(5, 0, 10, 'Gaming'));
      store.putChannel(channel(7, 0, 5, 'AFK'));
      store.putChannel(channel(20, 5, 0, r'Room\sA'));
      store.putChannel(channel(21, 5, 20, 'Room B'));

      final view = store.view;
      expect(view.rootChannels, [10, 5, 7]);
      expect(view.childrenOf(5), [20, 21]);
      expect(view.channel(21)!.name, 'Room B');
      expect(view.channel(20)!.parentId, 5);
      expect(view.channels.length, 5);
      expect(view.revision, 6);
    });

    test('a channel that names a missing predecessor is still shown', () {
      store.putChannel(channel(1, 0, 99, 'Orphan'));
      store.putChannel(channel(2, 0, 1, 'Second'));
      final roots = store.view.rootChannels;
      expect(roots.toSet(), {1, 2});
    });

    test('a channel row that repeats merges into what is known', () {
      store.putChannel(channel(1, 0, 0, 'Before', permanent: false));
      final (_, events) =
          store.putChannel({'cid': '1', 'channel_name': 'After'});
      final merged = store.view.channel(1)!;

      expect(merged.name, 'After');
      expect(merged.parentId, 0);
      expect(merged.isPermanent, isFalse);
      expect(merged.isTemporary, isTrue);
      expect(events.single, isA<ChannelAdded>());
    });

    test('clients are listed with their groups', () {
      store.seedServer({'virtualserver_name': 'S'}, ownClientId: 2);
      store.apply('notifyservergrouplist', {
        'sgid': '6',
        'name': 'Admin',
        'iconid': '300',
        'savedb': '1',
      });
      store.apply('notifyservergrouplist', {'sgid': '8', 'name': 'Normal'});
      store.apply('notifychannelgrouplist', {'cgid': '5', 'name': 'Operator'});
      store.apply('notifycliententerview', {
        'clid': '1',
        'ctid': '10',
        'client_nickname': 'Ro bo',
        'client_servergroups': '6,8',
        'client_channel_group_id': '5',
        'client_talk_power': '50',
      });
      store.apply('notifycliententerview', {
        'clid': '2',
        'client_nickname': 'Me',
      });

      final view = store.view;
      final robin = view.client(1)!;
      expect(robin.nickname, 'Ro bo');
      expect(robin.serverGroupIds, [6, 8]);
      expect(
          view.serverGroupsOf(robin).map((g) => g.name), ['Admin', 'Normal']);
      expect(view.channelGroupOf(robin)!.name, 'Operator');
      expect(view.serverGroups[6]!.iconId, 300);
      expect(view.serverGroups[6]!.saveToDatabase, isTrue);
      expect(view.serverGroups[8]!.saveToDatabase, isFalse);
      expect(view.clientsIn(10), [robin]);
      expect(view.ownClient!.nickname, 'Me');
      expect(view.client(1)!.talkPower, 50);
    });

    test('a group without an id changes nothing', () {
      final (view, events) =
          store.apply('notifyservergrouplist', {'name': 'x'});
      expect(events, isEmpty);
      expect(view.revision, 0);
    });
  });

  group('notifications', () {
    setUp(() {
      store.seedServer(
          {'virtualserver_name': 'S', 'virtualserver_icon_id': '1'},
          ownClientId: 3);
      store.putChannel(channel(1, 0, 0, 'Lobby'));
      store.putChannel(channel(2, 1, 0, 'Room'));
      store.apply('notifycliententerview', {
        'clid': '1',
        'ctid': '1',
        'client_nickname': 'Ann',
        'client_away': '0',
      });
    });

    test('a client is updated with the fields named', () {
      final (view, events) = store.apply('notifyclientupdated', {
        'clid': '1',
        'client_away': '1',
        'client_away_message': 'later',
      });
      final ann = view.client(1)!;

      expect(events.single, isA<ClientUpdated>());
      expect(ann.away, isTrue);
      expect(ann.awayMessage, 'later');
      expect(ann.nickname, 'Ann');
      expect(ann.channelId, 1);
    });

    test('a client that moves is reported from and to', () {
      final (view, events) = store.apply('notifyclientmoved', {
        'clid': '1',
        'ctid': '2',
        'reasonid': '4',
      });
      final moved = events.single as ClientMoved;

      expect(moved.fromChannelId, 1);
      expect(moved.client.channelId, 2);
      expect(view.clientsIn(1), isEmpty);
      expect(view.clientsIn(2).single.nickname, 'Ann');
    });

    test('a client that leaves is reported with the reason', () {
      final (view, events) = store.apply('notifyclientleftview', {
        'clid': '1',
        'reasonid': '5',
        'reasonmsg': 'kicked',
      });
      final left = events.single as ClientLeft;

      expect(left.reasonId, 5);
      expect(left.reasonMessage, 'kicked');
      expect(left.client.nickname, 'Ann');
      expect(view.clients, isEmpty);
    });

    test('a notification about an unknown client changes nothing', () {
      final before = store.view.revision;
      final (view, events) = store.apply('notifyclientupdated', {'clid': '9'});
      expect(events, isEmpty);
      expect(view.revision, before);
    });

    test('a channel is created, edited, moved and deleted', () {
      final (_, created) = store.apply(
        'notifychannelcreated',
        channel(9, 2, 0, 'New'),
      );
      expect(created.single, isA<ChannelAdded>());
      expect(store.view.channel(9)!.name, 'New');

      final (_, edited) = store.apply('notifychanneledited', {
        'cid': '9',
        'channel_name': 'Renamed',
        'channel_needed_talk_power': '10',
      });
      expect(edited.single,
          isA<ChannelChanged>().having((e) => e.moved, 'moved', isFalse));
      expect(store.view.channel(9)!.name, 'Renamed');
      expect(store.view.channel(9)!.neededTalkPower, 10);

      final (_, moved) =
          store.apply('notifychannelmoved', {'cid': '9', 'cpid': '1'});
      expect(moved.single,
          isA<ChannelChanged>().having((e) => e.moved, 'moved', isTrue));
      expect(store.view.channel(9)!.parentId, 1);

      final (_, deleted) = store.apply('notifychanneldeleted', {'cid': '9'});
      expect(deleted.single, isA<ChannelRemoved>());
      expect(store.view.channel(9), isNull);
    });

    test('a deletion of an unknown channel changes nothing', () {
      final (_, events) = store.apply('notifychanneldeleted', {'cid': '77'});
      expect(events, isEmpty);
    });

    test('the server is edited with the fields named', () {
      final (view, events) = store.apply('notifyserveredited', {
        'virtualserver_name': 'Renamed',
      });
      expect(events.single, isA<ServerUpdated>());
      expect(view.server!.name, 'Renamed');
      expect(view.server!.iconId, 1);
    });

    test('a notification the view does not model changes nothing', () {
      final before = store.view.revision;
      final (view, events) =
          store.apply('notifytalkstatuschange', {'clid': '1'});
      expect(events, isEmpty);
      expect(view.revision, before);
    });

    test('reset forgets everything', () {
      store.reset();
      expect(store.view.server, isNull);
      expect(store.view.channels, isEmpty);
      expect(store.view.clients, isEmpty);
      expect(store.view.revision, 0);
    });
  });

  group('channel fields', () {
    test('the flags and limits of the channel list', () {
      store.putChannel({
        'cid': '1',
        'channel_flag_semi_permanent': '1',
        'channel_flag_default': '1',
        'channel_flag_password': '1',
        'channel_maxclients': '8',
        'channel_maxfamilyclients': '-1',
        'channel_codec': '2',
        'channel_topic': 'Topic',
        'channel_description': 'Long text',
        'channel_icon_id': '500',
        'channel_needed_talk_power': '15',
      });
      final channel = store.view.channel(1)!;

      expect(channel.isSemiPermanent, isTrue);
      expect(channel.isPermanent, isFalse);
      expect(channel.isDefault, isTrue);
      expect(channel.hasPassword, isTrue);
      expect(channel.maxClients, 8);
      expect(channel.maxFamilyClients, -1);
      expect(channel.codec, 2);
      expect(channel.topic, 'Topic');
      expect(channel.description, 'Long text');
      expect(channel.iconId, 500);
      expect(channel.neededTalkPower, 15);
    });

    test('a client\'s flags', () {
      store.apply('notifycliententerview', {
        'clid': '1',
        'client_nickname': 'N',
        'client_away': '1',
        'client_input_muted': '1',
        'client_output_muted': '1',
        'client_output_hardware': '1',
        'client_is_recording': '1',
        'client_is_priority_speaker': '1',
        'client_is_channel_commander': '1',
        'client_country': 'de',
        'client_database_id': '42',
        'client_unique_identifier': 'uid=',
        'client_platform': 'Windows',
        'client_version': '3.6.2',
        'client_icon_id': '200',
        'client_badges': 'overwolf=0',
        'client_talk_request': '1',
        'client_is_talker': '1',
      });
      final client = store.view.client(1)!;

      expect(client.away, isTrue);
      expect(client.inputMuted, isTrue);
      expect(client.outputMuted, isTrue);
      expect(client.outputHardware, isTrue);
      expect(client.isRecording, isTrue);
      expect(client.isPrioritySpeaker, isTrue);
      expect(client.isChannelCommander, isTrue);
      expect(client.country, 'de');
      expect(client.databaseId, 42);
      expect(client.uniqueIdentifier, 'uid=');
      expect(client.platform, 'Windows');
      expect(client.version, '3.6.2');
      expect(client.iconId, 200);
      expect(client.badges, 'overwolf=0');
      expect(client.talkRequest, 1);
      expect(client.isTalker, isTrue);
      expect(client.isQuery, isFalse);
    });
  });
}
