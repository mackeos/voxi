// Badges of a client, as the server sends them in `client_badges`.
//
// What is known from a real server (2026-12-06): the field holds entries
// `name=value`, and the one category seen there was `Overwolf`, with `0` for
// most clients and `1` for a few. So an entry with the value `0` says that the
// client does NOT carry that badge; a badge is shown when its value is not
// `0`. A string with several entries is assumed to separate them with
// commas, the way other multi-valued fields do (`client_servergroups=6,7`);
// no server with more than one entry has been observed yet.
//
// The meaning of each category is the server's to define and is not guessed
// here: the interface shows the category's name as it comes.

/// One badge category of a client.
class ClientBadge {
  const ClientBadge({required this.name, required this.value});

  /// The category, as the server names it (for example `Overwolf`).
  final String name;

  /// The value the server gives it, as text.
  final String value;

  /// Whether the client carries the badge: the value is there and is not
  /// `0`.
  bool get isOn => value.isNotEmpty && value != '0';

  @override
  bool operator ==(Object other) =>
      other is ClientBadge && other.name == name && other.value == value;

  @override
  int get hashCode => Object.hash(name, value);

  @override
  String toString() => '$name=$value';
}

/// Reads a `client_badges` value into its entries, in the server's order.
List<ClientBadge> parseBadges(String raw) {
  final badges = <ClientBadge>[];
  for (final part in raw.split(',')) {
    final entry = part.trim();
    if (entry.isEmpty) continue;
    final equals = entry.indexOf('=');
    if (equals < 0) {
      badges.add(ClientBadge(name: entry, value: ''));
      continue;
    }
    final name = entry.substring(0, equals).trim();
    if (name.isEmpty) continue;
    badges.add(
        ClientBadge(name: name, value: entry.substring(equals + 1).trim()));
  }
  return badges;
}

/// Of [badges], the ones the client carries.
List<ClientBadge> visibleBadges(Iterable<ClientBadge> badges) => [
      for (final badge in badges)
        if (badge.isOn) badge
    ];
