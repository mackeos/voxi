/// Changes to the view of a server, in the order the server announced them.
///
/// The connection reports these next to each new [ServerView]; a holder that
/// only needs the current state can ignore them and read the view.
library;

import 'view.dart';

sealed class ViewEvent {
  const ViewEvent();
}

/// The server changed what it says about itself.
class ServerUpdated extends ViewEvent {
  const ServerUpdated(this.server);

  final ServerInfo server;
}

class ChannelAdded extends ViewEvent {
  const ChannelAdded(this.channel);

  final ChannelInfo channel;
}

class ChannelChanged extends ViewEvent {
  const ChannelChanged(this.channel, {this.moved = false});

  final ChannelInfo channel;

  /// Whether the channel changed parent or place among its siblings.
  final bool moved;
}

class ChannelRemoved extends ViewEvent {
  const ChannelRemoved(this.channelId);

  final int channelId;
}

/// A client appeared: it connected, or the connection just learned of it.
class ClientEntered extends ViewEvent {
  const ClientEntered(this.client);

  final ClientInfo client;
}

class ClientUpdated extends ViewEvent {
  const ClientUpdated(this.client);

  final ClientInfo client;
}

class ClientMoved extends ViewEvent {
  const ClientMoved(this.client, this.fromChannelId);

  final ClientInfo client;
  final int fromChannelId;
}

class ClientLeft extends ViewEvent {
  const ClientLeft(this.client,
      {required this.reasonId, this.reasonMessage = ''});

  /// The client as it was last seen.
  final ClientInfo client;

  /// Why it left, as the server numbers reasons: 0 by its own choice, 5
  /// kicked, 6 banned, 8 for a lost connection, and so on.
  final int reasonId;

  final String reasonMessage;
}

/// A server group or channel group was added, changed or removed.
class GroupsChanged extends ViewEvent {
  const GroupsChanged();
}
