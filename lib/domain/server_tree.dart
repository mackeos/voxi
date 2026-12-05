// Server tree model and fixture parser.
//
// The single most important rule: the server's channel tree is authoritative.
// Hierarchy, ordering, names, properties, users and states are server facts.
// This model preserves them verbatim; presentation may restyle but never
// reorder, flatten, rename, invent or drop them. Spacers stay real channels
// here so permission checks, search and exports always see server truth.

import 'spacers.dart';

/// Server-reported channel types.
enum ChannelType { permanent, semiPermanent, temporary, unknown }

/// A user exactly as the server reports them (M0: presence states only).
class UserEntry {
  const UserEntry({
    required this.name,
    this.inputMuted = false,
    this.outputMuted = false,
    this.away = false,
    this.talking = false,
  });

  final String name;
  final bool inputMuted;
  final bool outputMuted;
  final bool away;
  final bool talking;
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
    this.description,
  });

  final String id;
  final String name;
  final List<ChannelNode> children;
  final List<UserEntry> users;
  final ChannelType type;
  final bool hasPassword;
  final int? userLimit;
  final String? description;

  /// True when the documented spacer conventions match this channel's name.
  /// Recognition is presentation-only: the node keeps every server property.
  bool get isSpacer => recognizeSpacer(name) != null;
}

/// The server tree: hierarchy and ordering exactly as reported.
class ServerTree {
  const ServerTree({required this.serverName, required this.roots});

  final String serverName;
  final List<ChannelNode> roots;
}

/// Parses the JSON fixture format used by M0 tests and the mock workspace.
/// Array order is server-defined ordering and is preserved verbatim.
class ServerTreeParser {
  static ServerTree parse(Map<String, dynamic> json) {
    return ServerTree(
      serverName: (json['serverName'] ?? '').toString(),
      roots: _channels((json['channels'] as List<dynamic>?) ?? const []),
    );
  }

  static List<ChannelNode> _channels(List<dynamic> list) {
    return list.map(_channel).toList();
  }

  static ChannelNode _channel(dynamic raw) {
    final Map<String, dynamic> json = (raw as Map<Object?, Object?>).cast<String, dynamic>();
    return ChannelNode(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      type: _type(json['type']?.toString()),
      hasPassword: json['hasPassword'] as bool? ?? false,
      userLimit: json['userLimit'] as int?,
      description: json['description']?.toString(),
      users: ((json['users'] as List<dynamic>?) ?? const []).map(_user).toList(),
      children: _channels((json['children'] as List<dynamic>?) ?? const []),
    );
  }

  static UserEntry _user(dynamic raw) {
    final Map<String, dynamic> json = (raw as Map<Object?, Object?>).cast<String, dynamic>();
    return UserEntry(
      name: (json['name'] ?? '').toString(),
      inputMuted: json['inputMuted'] as bool? ?? false,
      outputMuted: json['outputMuted'] as bool? ?? false,
      away: json['away'] as bool? ?? false,
      talking: json['talking'] as bool? ?? false,
    );
  }

  static ChannelType _type(String? raw) => switch (raw) {
        'permanent' => ChannelType.permanent,
        'semi_permanent' => ChannelType.semiPermanent,
        'temporary' => ChannelType.temporary,
        _ => ChannelType.unknown,
      };
}
