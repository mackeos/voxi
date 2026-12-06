/// What the client knows of a server: its channels, the clients in them,
/// the groups, and what the server says about itself.
///
/// The server's channel tree is authoritative, and this is its faithful
/// image: channels keep the order and the hierarchy the server reports,
/// names are kept as they are (symbols, emoji and all), and a client keeps
/// every marker the server sends with it. A [ServerView] never changes under
/// its holder: the connection builds a new one for every change.
library;

/// What a server says about itself in `initserver`.
class ServerInfo {
  const ServerInfo({
    required this.name,
    this.id = 0,
    this.welcomeMessage = '',
    this.platform = '',
    this.version = '',
    this.uniqueIdentifier = '',
    this.hostMessage = '',
    this.hostMessageMode = 0,
    this.iconId = 0,
    this.maxClients = 0,
    this.country = '',
  });

  factory ServerInfo.fromParams(Map<String, String> p) => ServerInfo(
        id: _int(p, 'virtualserver_id'),
        name: p['virtualserver_name'] ?? '',
        welcomeMessage: p['virtualserver_welcomemessage'] ?? '',
        platform: p['virtualserver_platform'] ?? '',
        version: p['virtualserver_version'] ?? '',
        uniqueIdentifier: p['virtualserver_unique_identifier'] ?? '',
        hostMessage: p['virtualserver_hostmessage'] ?? '',
        hostMessageMode: _int(p, 'virtualserver_hostmessage_mode'),
        iconId: _int(p, 'virtualserver_icon_id'),
        maxClients: _int(p, 'virtualserver_maxclients'),
        country: p['virtualserver_country_code'] ?? '',
      );

  final int id;
  final String name;
  final String welcomeMessage;

  /// What the server runs, as it reports it: for example `Linux` or `Windows`
  /// for a TeamSpeak server, or the name of a compatible implementation.
  final String platform;
  final String version;
  final String uniqueIdentifier;
  final String hostMessage;
  final int hostMessageMode;
  final int iconId;
  final int maxClients;

  /// The country the server says it is in, as a two-letter code.
  final String country;

  ServerInfo merge(Map<String, String> p) {
    final next = ServerInfo.fromParams({..._toParams(), ...p});
    return next;
  }

  Map<String, String> _toParams() => {
        'virtualserver_id': '$id',
        'virtualserver_name': name,
        'virtualserver_welcomemessage': welcomeMessage,
        'virtualserver_platform': platform,
        'virtualserver_version': version,
        'virtualserver_unique_identifier': uniqueIdentifier,
        'virtualserver_hostmessage': hostMessage,
        'virtualserver_hostmessage_mode': '$hostMessageMode',
        'virtualserver_icon_id': '$iconId',
        'virtualserver_maxclients': '$maxClients',
        'virtualserver_country_code': country,
      };
}

/// A channel of the tree.
class ChannelInfo {
  const ChannelInfo({
    required this.id,
    this.parentId = 0,
    this.order = 0,
    this.name = '',
    this.topic = '',
    this.codec = 0,
    this.maxClients = 0,
    this.maxFamilyClients = 0,
    this.maxClientsUnlimited = false,
    this.maxFamilyClientsUnlimited = false,
    this.isPermanent = false,
    this.isSemiPermanent = false,
    this.isDefault = false,
    this.hasPassword = false,
    this.neededTalkPower = 0,
    this.iconId = 0,
    this.description = '',
  });

  factory ChannelInfo.fromParams(Map<String, String> p) =>
      ChannelInfo(id: _int(p, 'cid')).merge(p);

  final int id;

  /// The channel this one is in; 0 for a channel at the top of the tree.
  final int parentId;

  /// The id of the channel this one comes after among its siblings; 0 for
  /// the first.
  final int order;

  /// The name exactly as the server sends it.
  final String name;
  final String topic;
  final String description;

  /// The codec the channel asks for: a number the server assigns.
  final int codec;
  final int maxClients;
  final int maxFamilyClients;
  final bool maxClientsUnlimited;
  final bool maxFamilyClientsUnlimited;
  final bool isPermanent;
  final bool isSemiPermanent;

  /// Whether this is the channel a client joins without naming one.
  final bool isDefault;
  final bool hasPassword;
  final int neededTalkPower;

  /// The icon the channel shows, or 0 for none. An icon is an image the
  /// server keeps; its number alone does not say what it looks like.
  final int iconId;

  /// Whether the channel goes away when its last client leaves.
  bool get isTemporary => !isPermanent && !isSemiPermanent;

  /// A channel with the fields of [p] in place of its own. A notification
  /// names only what changed, so the rest is kept.
  ChannelInfo merge(Map<String, String> p) {
    // A channel moved by notification names its place as `order`, a channel
    // of the tree as `channel_order`.
    final orderText = p['channel_order'] ?? p['order'];
    return ChannelInfo(
      id: _int(p, 'cid', id),
      parentId: _int(p, 'cpid', parentId),
      order: int.tryParse(orderText ?? '') ?? order,
      name: p['channel_name'] ?? name,
      topic: p['channel_topic'] ?? topic,
      description: p['channel_description'] ?? description,
      codec: _int(p, 'channel_codec', codec),
      maxClients: _int(p, 'channel_maxclients', maxClients),
      maxFamilyClients: _int(p, 'channel_maxfamilyclients', maxFamilyClients),
      maxClientsUnlimited: _flag(
        p,
        'channel_flag_maxclients_unlimited',
        maxClientsUnlimited,
      ),
      maxFamilyClientsUnlimited: _flag(
        p,
        'channel_flag_maxfamilyclients_unlimited',
        maxFamilyClientsUnlimited,
      ),
      isPermanent: _flag(p, 'channel_flag_permanent', isPermanent),
      isSemiPermanent: _flag(p, 'channel_flag_semi_permanent', isSemiPermanent),
      isDefault: _flag(p, 'channel_flag_default', isDefault),
      hasPassword: _flag(p, 'channel_flag_password', hasPassword),
      neededTalkPower: _int(p, 'channel_needed_talk_power', neededTalkPower),
      iconId: _int(p, 'channel_icon_id', iconId),
    );
  }

  @override
  String toString() => 'channel $id "$name"';
}

/// A client on the server.
class ClientInfo {
  const ClientInfo({
    required this.id,
    this.databaseId = 0,
    this.nickname = '',
    this.uniqueIdentifier = '',
    this.channelId = 0,
    this.isQuery = false,
    this.away = false,
    this.awayMessage = '',
    this.inputMuted = false,
    this.outputMuted = false,
    this.outputOnlyMuted = false,
    this.inputHardware = false,
    this.outputHardware = false,
    this.isRecording = false,
    this.channelGroupId = 0,
    this.serverGroupIds = const [],
    this.talkPower = 0,
    this.talkRequest = 0,
    this.isTalker = false,
    this.isPrioritySpeaker = false,
    this.isChannelCommander = false,
    this.country = '',
    this.iconId = 0,
    this.avatar = '',
    this.badges = '',
    this.platform = '',
    this.version = '',
    this.idleTime = 0,
  });

  factory ClientInfo.fromParams(Map<String, String> p) =>
      ClientInfo(id: _int(p, 'clid')).merge(p);

  final int id;

  /// The id the server keeps the client under between connections.
  final int databaseId;

  /// The nickname exactly as the server sends it.
  final String nickname;
  final String uniqueIdentifier;

  /// The channel the client is in.
  final int channelId;

  /// Whether this is a server query connection rather than a person.
  final bool isQuery;

  final bool away;
  final String awayMessage;
  final bool inputMuted;
  final bool outputMuted;

  /// Muted by the channel, not by the client itself.
  final bool outputOnlyMuted;

  /// Whether the client has a microphone or speakers it reports.
  final bool inputHardware;
  final bool outputHardware;
  final bool isRecording;
  final int channelGroupId;

  /// The server groups of the client, by id, as the server lists them.
  final List<int> serverGroupIds;

  /// The talk power of the client, against the channel's requirement.
  final int talkPower;

  /// Whether the client asked for talk power.
  final int talkRequest;

  /// Whether talk power was granted in the channel.
  final bool isTalker;
  final bool isPrioritySpeaker;
  final bool isChannelCommander;

  /// A two-letter country code, or empty when the server does not tell.
  final String country;
  final int iconId;
  final String avatar;

  /// The badges of the client, as the server sends them.
  final String badges;
  final String platform;
  final String version;

  /// How long the client has been idle, in milliseconds.
  final int idleTime;

  /// A client with the fields of [p] in place of its own.
  ClientInfo merge(Map<String, String> p) => ClientInfo(
        id: _int(p, 'clid', id),
        databaseId: _int(p, 'client_database_id', databaseId),
        nickname: p['client_nickname'] ?? nickname,
        uniqueIdentifier: p['client_unique_identifier'] ?? uniqueIdentifier,
        channelId: _int(p, 'ctid', channelId),
        isQuery: _flag(p, 'client_type', isQuery),
        away: _flag(p, 'client_away', away),
        awayMessage: p['client_away_message'] ?? awayMessage,
        inputMuted: _flag(p, 'client_input_muted', inputMuted),
        outputMuted: _flag(p, 'client_output_muted', outputMuted),
        outputOnlyMuted: _flag(p, 'client_outputonly_muted', outputOnlyMuted),
        inputHardware: _flag(p, 'client_input_hardware', inputHardware),
        outputHardware: _flag(p, 'client_output_hardware', outputHardware),
        isRecording: _flag(p, 'client_is_recording', isRecording),
        channelGroupId: _int(p, 'client_channel_group_id', channelGroupId),
        serverGroupIds: p.containsKey('client_servergroups')
            ? _idList(p['client_servergroups'])
            : serverGroupIds,
        talkPower: _int(p, 'client_talk_power', talkPower),
        talkRequest: _int(p, 'client_talk_request', talkRequest),
        isTalker: _flag(p, 'client_is_talker', isTalker),
        isPrioritySpeaker:
            _flag(p, 'client_is_priority_speaker', isPrioritySpeaker),
        isChannelCommander:
            _flag(p, 'client_is_channel_commander', isChannelCommander),
        country: p['client_country'] ?? country,
        iconId: _int(p, 'client_icon_id', iconId),
        avatar: p['client_flag_avatar'] ?? avatar,
        badges: p['client_badges'] ?? badges,
        platform: p['client_platform'] ?? platform,
        version: p['client_version'] ?? version,
        idleTime: _int(p, 'client_idle_time', idleTime),
      );

  @override
  String toString() => 'client $id "$nickname"';
}

/// A server group or a channel group.
class GroupInfo {
  const GroupInfo({
    required this.id,
    this.name = '',
    this.type = 0,
    this.iconId = 0,
    this.saveToDatabase = false,
    this.sortId = 0,
    this.nameMode = 0,
    this.modifyPower = 0,
    this.memberAddPower = 0,
    this.memberRemovePower = 0,
  });

  factory GroupInfo.fromParams(Map<String, String> p) => GroupInfo(
        id: _int(p, 'sgid', _int(p, 'cgid')),
        name: p['name'] ?? '',
        type: _int(p, 'type'),
        iconId: _int(p, 'iconid'),
        saveToDatabase: _flag(p, 'savedb', false),
        sortId: _int(p, 'sortid'),
        nameMode: _int(p, 'namemode'),
        modifyPower: _int(p, 'n_modifyp'),
        memberAddPower: _int(p, 'n_member_addp'),
        memberRemovePower: _int(p, 'n_member_removep'),
      );

  final int id;
  final String name;

  /// 1 for a template group, 0 for a regular one, 2 for a query group.
  final int type;
  final int iconId;
  final bool saveToDatabase;
  final int sortId;

  /// How the official client shows the name next to a client: 0 before the
  /// nickname, 1 after it, 2 not at all.
  final int nameMode;
  final int modifyPower;
  final int memberAddPower;
  final int memberRemovePower;
}

/// The image of a server at one moment.
class ServerView {
  const ServerView({
    this.server,
    this.ownClientId = 0,
    this.channels = const {},
    this.clients = const {},
    this.serverGroups = const {},
    this.channelGroups = const {},
    this.revision = 0,
  });

  static const ServerView empty = ServerView();

  final ServerInfo? server;

  /// This client's own id on the server; 0 before the server assigned one.
  final int ownClientId;
  final Map<int, ChannelInfo> channels;
  final Map<int, ClientInfo> clients;
  final Map<int, GroupInfo> serverGroups;
  final Map<int, GroupInfo> channelGroups;

  /// Counts the changes since the connection started.
  final int revision;

  ChannelInfo? channel(int id) => channels[id];
  ClientInfo? client(int id) => clients[id];
  ClientInfo? get ownClient => clients[ownClientId];

  /// The channels at the top of the tree, in the server's order.
  List<int> get rootChannels => childrenOf(0);

  /// The channels directly in [parentId], in the server's order.
  List<int> childrenOf(int parentId) {
    final children = <int>[];
    for (final channel in channels.values) {
      if (channel.parentId == parentId) children.add(channel.id);
    }
    return orderSiblings(children.map((id) => channels[id]!));
  }

  /// The clients in [channelId], by id.
  List<ClientInfo> clientsIn(int channelId) => [
        for (final client in clients.values)
          if (client.channelId == channelId) client,
      ]..sort((a, b) => a.id.compareTo(b.id));

  /// The server groups of [client], in the order the server lists them.
  List<GroupInfo> serverGroupsOf(ClientInfo client) => [
        for (final id in client.serverGroupIds)
          if (serverGroups[id] case final group?) group,
      ];

  /// The channel group of [client] in the channel it is in, if any.
  GroupInfo? channelGroupOf(ClientInfo client) =>
      channelGroups[client.channelGroupId];
}

/// Puts sibling channels in the server's order.
///
/// A channel names the channel it comes after in `channel_order`, which
/// makes the siblings a linked list starting at the channel that names 0.
/// A channel that names a channel missing from the list, or that is not
/// reachable from the start, is kept and placed by id, so nothing is dropped
/// while the tree changes.
List<int> orderSiblings(Iterable<ChannelInfo> siblings) {
  final sorted = siblings.toList()..sort((a, b) => a.id.compareTo(b.id));
  final ids = {for (final channel in sorted) channel.id};
  final followers = <int, List<int>>{};
  final heads = <int>[];
  final loose = <int>[];
  for (final channel in sorted) {
    if (channel.order == 0) {
      heads.add(channel.id);
    } else if (ids.contains(channel.order)) {
      followers.putIfAbsent(channel.order, () => []).add(channel.id);
    } else {
      loose.add(channel.id);
    }
  }

  final ordered = <int>[];
  final placed = <int>{};
  void place(int id) {
    if (placed.add(id)) ordered.add(id);
  }

  for (final id in heads) {
    place(id);
  }
  for (final id in loose) {
    place(id);
  }
  // The list grows as it is walked, so every follower is visited in turn.
  for (var i = 0; i < ordered.length; i++) {
    for (final follower in followers[ordered[i]] ?? const <int>[]) {
      place(follower);
    }
  }
  for (final channel in sorted) {
    place(channel.id);
  }
  return ordered;
}

int _int(Map<String, String> p, String key, [int fallback = 0]) =>
    int.tryParse(p[key] ?? '') ?? fallback;

bool _flag(Map<String, String> p, String key, bool fallback) =>
    p.containsKey(key) ? _int(p, key) != 0 : fallback;

List<int> _idList(String? text) => [
      for (final part in (text ?? '').split(','))
        if (int.tryParse(part) case final id?) id,
    ];
