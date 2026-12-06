// Server tree model, built from a fixture or from the live view of a server.
//
// The single most important rule: the server's channel tree is authoritative.
// Hierarchy, ordering, names, properties, users and states are server facts.
// This model preserves them verbatim; presentation may restyle but never
// reorder, flatten, rename, invent or drop them. Spacers stay real channels
// here so permission checks, search and exports always see server truth.

import 'package:ts3_protocol/ts3_protocol.dart';

import 'badges.dart';
import 'spacers.dart';

/// Server-reported channel types.
enum ChannelType { permanent, semiPermanent, temporary, unknown }

/// A user exactly as the server reports them.
class UserEntry {
  const UserEntry({
    required this.name,
    this.id = '',
    this.inputMuted = false,
    this.outputMuted = false,
    this.mutedByChannel = false,
    this.away = false,
    this.talking = false,
    this.isRecording = false,
    this.isChannelCommander = false,
    this.isPrioritySpeaker = false,
    this.country = '',
    this.badges = const [],
    this.serverGroups = const [],
    this.channelGroup = '',
    this.talkPower = 0,
    this.idleMillis = 0,
    this.isSelf = false,
  });

  final String id;
  final String name;

  /// The client turned its microphone off.
  final bool inputMuted;

  /// The client turned its speakers off ("deafen").
  final bool outputMuted;

  /// The channel keeps the client from talking, for want of talk power.
  final bool mutedByChannel;

  final bool away;

  /// No voice is received in this version, so this is never set from a
  /// server; a fixture uses it to show the state.
  final bool talking;

  final bool isRecording;
  final bool isChannelCommander;
  final bool isPrioritySpeaker;

  /// A two-letter country code, or empty when the server does not tell.
  final String country;

  /// The badge entries the server sent, also those with the value `0`.
  final List<ClientBadge> badges;

  /// The names of the client's server groups, in the server's order. A group
  /// the server has not described is left out.
  final List<String> serverGroups;

  /// The name of the client's channel group, or empty.
  final String channelGroup;

  final int talkPower;

  /// How long the client has been idle, in milliseconds.
  final int idleMillis;

  /// Whether this is the client the app is connected as.
  final bool isSelf;

  /// The badges the client carries.
  List<ClientBadge> get shownBadges => visibleBadges(badges);
}

/// A channel as the server defines it.
class ChannelNode {
  const ChannelNode({
    required this.id,
    required this.name,
    required this.children,
    required this.users,
    this.type = ChannelType.unknown,
    this.hasPassword = false,
    this.userLimit,
    this.topic = '',
    this.description,
    this.isDefault = false,
    this.neededTalkPower = 0,
    this.iconId = 0,
  });

  final String id;
  final String name;
  final List<ChannelNode> children;
  final List<UserEntry> users;
  final ChannelType type;
  final bool hasPassword;

  /// How many clients the channel takes, or null when the server sets no
  /// limit.
  final int? userLimit;
  final String topic;
  final String? description;

  /// The channel a client joins when it names none.
  final bool isDefault;
  final int neededTalkPower;

  /// The icon the channel shows, or 0 for none. Icons are images the server
  /// keeps and are not fetched in this version, so only the fact that there
  /// is one can be shown.
  final int iconId;

  /// True when the documented spacer conventions match this channel's name.
  /// Recognition is presentation-only: the node keeps every server property.
  bool get isSpacer => recognizeSpacer(name) != null;
}

/// The server tree: hierarchy and ordering exactly as reported.
class ServerTree {
  const ServerTree({
    required this.serverName,
    required this.roots,
    this.serverVersion = '',
    this.platform = '',
    this.ownChannelId,
    this.clientCount,
  });

  final String serverName;

  /// What the server says it runs, or empty for a fixture that does not say.
  final String serverVersion;
  final String platform;
  final List<ChannelNode> roots;

  /// The channel the app's own client is in, when connected.
  final int? ownChannelId;

  /// How many clients are on the server, when known.
  final int? clientCount;

  /// Builds the tree from what the connection knows of the server.
  ///
  /// Server query connections are not people and are left out; everything
  /// else is taken as the view holds it: channel order from the server's
  /// list, clients in the order of their id.
  static ServerTree fromView(ServerView view) {
    final self = view.ownClient;
    var clients = 0;
    List<UserEntry> usersOf(int channelId) => [
          for (final client in view.clientsIn(channelId))
            if (!client.isQuery)
              UserEntry(
                id: '${client.id}',
                name: client.nickname,
                inputMuted: client.inputMuted,
                outputMuted: client.outputMuted,
                mutedByChannel: client.outputOnlyMuted,
                away: client.away,
                isRecording: client.isRecording,
                isChannelCommander: client.isChannelCommander,
                isPrioritySpeaker: client.isPrioritySpeaker,
                country: client.country,
                badges: parseBadges(client.badges),
                serverGroups: [
                  for (final group in view.serverGroupsOf(client)) group.name,
                ],
                channelGroup: view.channelGroupOf(client)?.name ?? '',
                talkPower: client.talkPower,
                idleMillis: client.idleTime,
                isSelf: client.id == view.ownClientId,
              ),
        ];
    for (final client in view.clients.values) {
      if (!client.isQuery) clients++;
    }

    ChannelNode nodeOf(int channelId) {
      final channel = view.channel(channelId)!;
      final limit = channel.maxClientsUnlimited ? 0 : channel.maxClients;
      return ChannelNode(
        id: '${channel.id}',
        name: channel.name,
        type: channel.isPermanent
            ? ChannelType.permanent
            : channel.isSemiPermanent
                ? ChannelType.semiPermanent
                : ChannelType.temporary,
        hasPassword: channel.hasPassword,
        userLimit: limit > 0 ? limit : null,
        topic: channel.topic,
        description: channel.description,
        isDefault: channel.isDefault,
        neededTalkPower: channel.neededTalkPower,
        iconId: channel.iconId,
        users: usersOf(channel.id),
        children: [
          for (final id in view.childrenOf(channelId)) nodeOf(id),
        ],
      );
    }

    return ServerTree(
      serverName: view.server?.name ?? '',
      serverVersion: view.server?.version ?? '',
      platform: view.server?.platform ?? '',
      roots: [for (final id in view.rootChannels) nodeOf(id)],
      ownChannelId: self?.channelId,
      clientCount: clients,
    );
  }
}

/// Parses the JSON fixture format used by the tests and the preview.
/// Array order is server-defined ordering and is preserved verbatim.
class ServerTreeParser {
  static ServerTree parse(Map<String, dynamic> json) {
    return ServerTree(
      serverName: (json['serverName'] ?? '').toString(),
      serverVersion: (json['serverVersion'] ?? '').toString(),
      platform: (json['platform'] ?? '').toString(),
      ownChannelId: json['ownChannelId'] as int?,
      clientCount: json['clientCount'] as int?,
      roots: _channels((json['channels'] as List<dynamic>?) ?? const []),
    );
  }

  static List<ChannelNode> _channels(List<dynamic> list) {
    return list.map(_channel).toList();
  }

  static ChannelNode _channel(dynamic raw) {
    final Map<String, dynamic> json =
        (raw as Map<Object?, Object?>).cast<String, dynamic>();
    return ChannelNode(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      type: _type(json['type']?.toString()),
      hasPassword: json['hasPassword'] as bool? ?? false,
      userLimit: json['userLimit'] as int?,
      topic: (json['topic'] ?? '').toString(),
      description: json['description']?.toString(),
      isDefault: json['isDefault'] as bool? ?? false,
      neededTalkPower: (json['neededTalkPower'] as int?) ?? 0,
      iconId: (json['iconId'] as int?) ?? 0,
      users:
          ((json['users'] as List<dynamic>?) ?? const []).map(_user).toList(),
      children: _channels((json['children'] as List<dynamic>?) ?? const []),
    );
  }

  static UserEntry _user(dynamic raw) {
    final Map<String, dynamic> json =
        (raw as Map<Object?, Object?>).cast<String, dynamic>();
    return UserEntry(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      inputMuted: json['inputMuted'] as bool? ?? false,
      outputMuted: json['outputMuted'] as bool? ?? false,
      mutedByChannel: json['mutedByChannel'] as bool? ?? false,
      away: json['away'] as bool? ?? false,
      talking: json['talking'] as bool? ?? false,
      isRecording: json['isRecording'] as bool? ?? false,
      isChannelCommander: json['isChannelCommander'] as bool? ?? false,
      isPrioritySpeaker: json['isPrioritySpeaker'] as bool? ?? false,
      country: (json['country'] ?? '').toString(),
      // A fixture writes the string the server sends, read by the same rule.
      badges: parseBadges((json['badges'] ?? '').toString()),
      serverGroups: [
        for (final group
            in (json['serverGroups'] as List<dynamic>?) ?? const [])
          group.toString(),
      ],
      channelGroup: (json['channelGroup'] ?? '').toString(),
      talkPower: (json['talkPower'] as int?) ?? 0,
      idleMillis: (json['idleMillis'] as int?) ?? 0,
      isSelf: json['isSelf'] as bool? ?? false,
    );
  }

  static ChannelType _type(String? raw) => switch (raw) {
        'permanent' => ChannelType.permanent,
        'semi_permanent' => ChannelType.semiPermanent,
        'temporary' => ChannelType.temporary,
        _ => ChannelType.unknown,
      };
}
