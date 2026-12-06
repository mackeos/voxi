/// Applies what the server announces to the view of it.
///
/// The store holds the current state and, for every notification, builds the
/// next [ServerView] from it and lists what changed. Notifications name only
/// the fields that changed, so an update is merged into what is already
/// known.
library;

import 'events.dart';
import 'view.dart';

class ViewStore {
  ServerView _view = ServerView.empty;

  /// The current view.
  ServerView get view => _view;

  /// Forgets everything, for a new connection.
  void reset() => _view = ServerView.empty;

  /// Sets what the server said about itself in `initserver`.
  (ServerView, List<ViewEvent>) seedServer(
    Map<String, String> params, {
    required int ownClientId,
  }) {
    final server = ServerInfo.fromParams(params);
    _view = ServerView(
      server: server,
      ownClientId: ownClientId,
      revision: _view.revision + 1,
    );
    return (_view, [ServerUpdated(server)]);
  }

  /// Adds or replaces a channel. The rows of the welcome `channellist` and
  /// `notifychannelcreated` both arrive here.
  (ServerView, List<ViewEvent>) putChannel(Map<String, String> params) {
    final id = _int(params['cid']);
    final existing = _view.channels[id];
    final channel = existing == null
        ? ChannelInfo.fromParams(params)
        : existing.merge(params);
    _view = ServerView(
      server: _view.server,
      ownClientId: _view.ownClientId,
      channels: {..._view.channels, channel.id: channel},
      clients: _view.clients,
      serverGroups: _view.serverGroups,
      channelGroups: _view.channelGroups,
      revision: _view.revision + 1,
    );
    return (_view, [ChannelAdded(channel)]);
  }

  /// Adds or updates clients from rows that list them, as the answer to
  /// `clientlist` does. Such a row names the client's channel `cid`, where an
  /// announcement of one client says `ctid`. A client the view already knows
  /// keeps what the row does not say; nothing is removed, because a client
  /// that connected while the list was on its way is not in it.
  (ServerView, List<ViewEvent>) putClients(
    Iterable<Map<String, String>> rows,
  ) {
    final events = <ViewEvent>[];
    var clients = _view.clients;
    for (final row in rows) {
      final id = _int(row['clid']);
      if (id == 0) continue;
      final params = {
        ...row,
        if (row['cid'] case final channel?) 'ctid': channel,
      };
      final existing = clients[id];
      final client = (existing ?? ClientInfo(id: id)).merge(params);
      clients = {...clients, id: client};
      events.add(
        existing == null ? ClientEntered(client) : ClientUpdated(client),
      );
    }
    if (events.isEmpty) return (_view, events);
    _view = ServerView(
      server: _view.server,
      ownClientId: _view.ownClientId,
      channels: _view.channels,
      clients: clients,
      serverGroups: _view.serverGroups,
      channelGroups: _view.channelGroups,
      revision: _view.revision + 1,
    );
    return (_view, events);
  }

  /// Applies one notification.
  (ServerView, List<ViewEvent>) apply(String name, Map<String, String> p) {
    final events = <ViewEvent>[];
    var channels = _view.channels;
    var clients = _view.clients;
    var serverGroups = _view.serverGroups;
    var channelGroups = _view.channelGroups;
    ServerInfo? server = _view.server;

    switch (name) {
      case 'notifycliententerview':
        final client = ClientInfo.fromParams(p);
        clients = {...clients, client.id: client};
        events.add(ClientEntered(client));
      case 'notifyclientupdated':
        final existing = _view.clients[_int(p['clid'])];
        if (existing != null) {
          final client = existing.merge(p);
          clients = {...clients, client.id: client};
          events.add(ClientUpdated(client));
        }
      case 'notifyclientmoved':
        final existing = _view.clients[_int(p['clid'])];
        if (existing != null) {
          final client = existing.merge(p);
          clients = {...clients, client.id: client};
          events.add(ClientMoved(client, existing.channelId));
        }
      case 'notifyclientleftview':
        final id = _int(p['clid']);
        final existing = _view.clients[id];
        if (existing != null) {
          clients = {...clients}..remove(id);
          events.add(
            ClientLeft(
              existing,
              reasonId: _int(p['reasonid']),
              reasonMessage: p['reasonmsg'] ?? '',
            ),
          );
        }
      case 'notifychannelcreated':
        final channel = ChannelInfo.fromParams(p);
        channels = {...channels, channel.id: channel};
        events.add(ChannelAdded(channel));
      case 'notifychanneledited':
      case 'notifychannelmoved':
        final id = _int(p['cid']);
        final existing = _view.channels[id];
        if (existing != null) {
          final channel = existing.merge(p);
          channels = {...channels, channel.id: channel};
          events.add(
            ChannelChanged(
              channel,
              moved: p.containsKey('channel_order') ||
                  p.containsKey('order') ||
                  p.containsKey('cpid'),
            ),
          );
        }
      case 'notifychanneldeleted':
        final id = _int(p['cid']);
        if (channels.containsKey(id)) {
          channels = {...channels}..remove(id);
          events.add(ChannelRemoved(id));
        }
      case 'notifyserveredited':
        final current = _view.server;
        if (current != null) {
          server = current.merge(p);
          events.add(ServerUpdated(server));
        }
      case 'notifyservergrouplist':
        final group = GroupInfo.fromParams(p);
        if (group.id != 0) {
          serverGroups = {...serverGroups, group.id: group};
          events.add(const GroupsChanged());
        }
      case 'notifychannelgrouplist':
        final group = GroupInfo.fromParams(p);
        if (group.id != 0) {
          channelGroups = {...channelGroups, group.id: group};
          events.add(const GroupsChanged());
        }
      default:
        // A notification the view does not model changes nothing in it.
        return (_view, events);
    }

    if (events.isEmpty) return (_view, events);
    _view = ServerView(
      server: server,
      ownClientId: _view.ownClientId,
      channels: channels,
      clients: clients,
      serverGroups: serverGroups,
      channelGroups: channelGroups,
      revision: _view.revision + 1,
    );
    return (_view, events);
  }
}

int _int(String? text) => int.tryParse(text ?? '') ?? 0;
