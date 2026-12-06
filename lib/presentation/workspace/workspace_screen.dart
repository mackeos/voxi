import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:ts3_protocol/ts3_protocol.dart';

import '../../app/services.dart';
import '../../design/components.dart';
import '../../design/status.dart';
import '../../design/tokens.dart';
import '../../domain/server_tree.dart';
import '../../persistence/schema.dart';
import '../../session/session_controller.dart';
import 'channel_tree_view.dart';
import 'connecting_view.dart';
import 'details_sheets.dart';

/// The server's channel tree: the live one while connected, and before that
/// a clearly marked preview in the shape of real servers.
class WorkspaceScreen extends StatelessWidget {
  const WorkspaceScreen({
    super.key,
    required this.services,
    this.onConnectRequested,
  });

  final AppServices services;

  /// Opens the list of servers, for a user who is not connected yet.
  final VoidCallback? onConnectRequested;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: services.sessions,
      builder: (BuildContext context, Widget? _) {
        return switch (services.sessions.phase) {
          SessionPhase.connected => _LiveWorkspace(services: services),
          SessionPhase.connecting ||
          SessionPhase.improvingIdentity =>
            ConnectingView(services: services),
          SessionPhase.failed => _FailedWorkspace(
              services: services,
              onConnectRequested: onConnectRequested,
            ),
          SessionPhase.idle => _PreviewWorkspace(
              services: services,
              onConnectRequested: onConnectRequested,
            ),
        };
      },
    );
  }
}

TextStyle _style(double size, FontWeight weight, Color color,
        {double? height}) =>
    TextStyle(
      fontFamily: 'Roboto',
      fontSize: size,
      fontWeight: weight,
      height: height,
      color: color,
    );

/// Sample trees, for the time before the first connection.
const List<(String, String)> _samples = <(String, String)>[
  ('tree_variety.json', 'Symbols and spacers'),
  ('tree_deep.json', 'Deeply nested'),
  ('tree_spacers.json', 'Every spacer style'),
  ('tree_plain.json', 'Without spacers'),
];

/// What the workspace shows while no server is connected.
class _PreviewWorkspace extends StatefulWidget {
  const _PreviewWorkspace({required this.services, this.onConnectRequested});

  final AppServices services;
  final VoidCallback? onConnectRequested;

  @override
  State<_PreviewWorkspace> createState() => _PreviewWorkspaceState();
}

/// The way the app reads a sample: from its assets.
Future<String> loadFixtureFromAssets(String asset) =>
    rootBundle.loadString('assets/fixtures/$asset');

/// Reads one of the sample trees. Widget tests replace this with a plain
/// file read: the asset bundle does not answer under the test's fake time.
Future<String> Function(String asset) loadFixtureText = loadFixtureFromAssets;

class _PreviewWorkspaceState extends State<_PreviewWorkspace> {
  int _sample = 0;

  /// The trees already read, by asset.
  final Map<String, ServerTree> _trees = <String, ServerTree>{};

  late Future<ServerTree> _tree = _load(_samples[_sample].$1);

  Future<ServerTree> _load(String asset) async {
    final ServerTree? known = _trees[asset];
    if (known != null) return known;
    final String raw = await loadFixtureText(asset);
    final Object? decoded = jsonDecode(raw);
    return _trees[asset] = ServerTreeParser.parse(
      (decoded as Map<Object?, Object?>).cast<String, dynamic>(),
    );
  }

  void _choose(int index) {
    setState(() {
      _sample = index;
      _tree = _load(_samples[index].$1);
    });
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Workspace'),
        actions: const <Widget>[
          Padding(
            padding: EdgeInsets.only(right: VoxiSpacing.l),
            child: Center(child: StatusChip(status: HonestStatus.mocked)),
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const Padding(
            padding: EdgeInsets.fromLTRB(
              VoxiSpacing.l,
              VoxiSpacing.s,
              VoxiSpacing.l,
              0,
            ),
            child: Notice(
              text: 'Not connected. This is sample data in the shape of real '
                  'servers: connect to a server to see its tree as it is now.',
            ),
          ),
          SizedBox(
            height: 64,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(
                horizontal: VoxiSpacing.l,
                vertical: VoxiSpacing.s,
              ),
              itemCount: _samples.length,
              separatorBuilder: (BuildContext context, int index) =>
                  const SizedBox(width: VoxiSpacing.s),
              itemBuilder: (BuildContext context, int index) => ChoiceChip(
                label: Text(_samples[index].$2),
                selected: _sample == index,
                onSelected: (_) => _choose(index),
              ),
            ),
          ),
          FutureBuilder<ServerTree>(
            future: _tree,
            builder:
                (BuildContext context, AsyncSnapshot<ServerTree> snapshot) {
              final ServerTree? tree = snapshot.data;
              if (tree == null) {
                return const Expanded(
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              return Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        VoxiSpacing.l,
                        VoxiSpacing.xs,
                        VoxiSpacing.l,
                        VoxiSpacing.s,
                      ),
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              tree.serverName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: _style(
                                  15.5, FontWeight.w700, scheme.onSurface),
                            ),
                          ),
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(0, 36),
                              padding: const EdgeInsets.symmetric(
                                horizontal: VoxiSpacing.l,
                              ),
                              visualDensity: VisualDensity.compact,
                            ),
                            onPressed: widget.onConnectRequested,
                            icon: const Icon(Icons.login_rounded, size: 17),
                            label: const Text('Connect to a server'),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: ChannelTreeView(
                        tree: tree,
                        onChannelTap: (ChannelNode node) =>
                            showChannelDetails(context, node),
                        onUserTap: (UserEntry user) =>
                            showUserDetails(context, user),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

/// The tree of the server the app is connected to.
class _LiveWorkspace extends StatefulWidget {
  const _LiveWorkspace({required this.services});

  final AppServices services;

  @override
  State<_LiveWorkspace> createState() => _LiveWorkspaceState();
}

class _LiveWorkspaceState extends State<_LiveWorkspace> {
  final TextEditingController _filter = TextEditingController();
  bool _filtering = false;

  /// The tree is read again only when the server's view has changed: the
  /// session also notifies for each line of the connection log.
  ServerView? _viewOf;
  ServerTree _tree = const ServerTree(serverName: '', roots: <ChannelNode>[]);

  @override
  void dispose() {
    _filter.dispose();
    super.dispose();
  }

  ServerTree _treeOf(ServerView? view) {
    if (view != null && !identical(view, _viewOf)) {
      _viewOf = view;
      _tree = ServerTree.fromView(view);
    }
    return _tree;
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final SessionController sessions = widget.services.sessions;
    final ServerView? view = sessions.view;
    final ServerTree tree = _treeOf(view);

    final String online = '${tree.clientCount ?? 0} online';
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              tree.serverName.isEmpty ? 'Server' : tree.serverName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _style(17, FontWeight.w700, scheme.onSurface, height: 1.2),
            ),
            Text(
              [
                if (tree.serverVersion.isNotEmpty) tree.serverVersion,
                online,
              ].join('  ·  '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _style(VoxiType.caption + 1, FontWeight.w500,
                  scheme.onSurfaceVariant),
            ),
          ],
        ),
        actions: <Widget>[
          IconButton(
            tooltip: 'Filter',
            isSelected: _filtering,
            onPressed: () => setState(() {
              _filtering = !_filtering;
              if (!_filtering) _filter.clear();
            }),
            icon: const Icon(Icons.search_rounded),
          ),
          IconButton(
            tooltip: 'Refresh',
            onPressed: sessions.refreshUsers,
            icon: const Icon(Icons.refresh_rounded),
          ),
          PopupMenuButton<String>(
            tooltip: 'More',
            icon: const Icon(Icons.more_vert_rounded),
            onSelected: (String choice) {
              if (choice == 'info') {
                _showServerInfo(context, sessions, tree);
              } else if (choice == 'log') {
                _showLog(context, sessions);
              } else if (choice == 'disconnect') {
                sessions.disconnect();
              }
            },
            itemBuilder: (BuildContext context) =>
                const <PopupMenuEntry<String>>[
              PopupMenuItem<String>(
                value: 'info',
                child: ListTile(
                  leading: Icon(Icons.info_outline_rounded),
                  title: Text('About this connection'),
                ),
              ),
              PopupMenuItem<String>(
                value: 'log',
                child: ListTile(
                  leading: Icon(Icons.receipt_long_outlined),
                  title: Text('Connection log'),
                ),
              ),
              PopupMenuItem<String>(
                value: 'disconnect',
                child: ListTile(
                  leading: Icon(Icons.logout_rounded),
                  title: Text('Disconnect'),
                ),
              ),
            ],
          ),
          const SizedBox(width: VoxiSpacing.s),
        ],
      ),
      body: Column(
        children: <Widget>[
          if (_filtering)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                VoxiSpacing.l,
                VoxiSpacing.m,
                VoxiSpacing.l,
                0,
              ),
              child: TextField(
                controller: _filter,
                autofocus: true,
                onChanged: (String _) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Filter channels and people',
                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                  suffixIcon: _filter.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear',
                          onPressed: () => setState(_filter.clear),
                          icon: const Icon(Icons.close_rounded, size: 18),
                        ),
                ),
              ),
            ),
          if (sessions.note != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                VoxiSpacing.l,
                VoxiSpacing.m,
                VoxiSpacing.l,
                0,
              ),
              child: Notice(kind: NoticeKind.warning, text: sessions.note!),
            ),
          _ReadOnlyStrip(
            onTap: () => _showServerInfo(context, sessions, tree),
          ),
          Expanded(
            child: ChannelTreeView(
              tree: tree,
              filter: _filter.text,
              bringIntoView: tree.ownChannelId?.toString(),
              onChannelTap: (ChannelNode node) =>
                  showChannelDetails(context, node),
              onUserTap: (UserEntry user) => showUserDetails(context, user),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showServerInfo(
    BuildContext context,
    SessionController sessions,
    ServerTree tree,
  ) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (BuildContext context) =>
          _ServerInfoSheet(sessions: sessions, tree: tree),
    );
  }

  Future<void> _showLog(BuildContext context, SessionController sessions) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (BuildContext context) => _LogSheet(sessions: sessions),
    );
  }
}

/// Says, on every screen of the live tree, what this version does not do.
class _ReadOnlyStrip extends StatelessWidget {
  const _ReadOnlyStrip({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerLowest,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: VoxiSpacing.l,
            vertical: VoxiSpacing.s,
          ),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
          ),
          child: Row(
            children: <Widget>[
              const StatusChip(status: HonestStatus.partiallyImplemented),
              const SizedBox(width: VoxiSpacing.s),
              Expanded(
                child: Text(
                  'Read-only: no voice and no channel switching yet. Tap for '
                  'what this version does.',
                  style: _style(VoxiType.caption + 1, FontWeight.w500,
                      scheme.onSurfaceVariant),
                ),
              ),
              Icon(Icons.chevron_right_rounded,
                  size: 18, color: scheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

/// What the connection is and what it can and cannot do.
class _ServerInfoSheet extends StatelessWidget {
  const _ServerInfoSheet({required this.sessions, required this.tree});

  final SessionController sessions;
  final ServerTree tree;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final int channels = sessions.view?.channels.length ?? 0;
    final ChannelNode? own = _find(tree.roots, '${tree.ownChannelId}');
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(
        VoxiSpacing.l,
        0,
        VoxiSpacing.l,
        VoxiSpacing.xl,
      ),
      children: <Widget>[
        Text(
          tree.serverName.isEmpty ? 'Server' : tree.serverName,
          style: _style(VoxiType.title, FontWeight.w700, scheme.onSurface,
              height: 1.25),
        ),
        const SizedBox(height: VoxiSpacing.xs),
        Text(
          [
            if (tree.serverVersion.isNotEmpty) 'Version ${tree.serverVersion}',
            if (tree.platform.isNotEmpty) 'on ${tree.platform}',
          ].join(' '),
          style:
              _style(VoxiType.body, FontWeight.w400, scheme.onSurfaceVariant),
        ),
        const SizedBox(height: VoxiSpacing.m),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: <Widget>[
            if (tree.platform.isNotEmpty) Tag(tree.platform),
            Tag('${tree.clientCount ?? 0} online'),
            Tag('$channels channels'),
            if (own != null) Tag('You are in ${own.name}'),
          ],
        ),
        const SizedBox(height: VoxiSpacing.xl),
        const SectionLabel('What this version does'),
        for (final String line in const <String>[
          'Joins a server with a nickname and an identity created on this device.',
          'Shows the channel tree as the server defines it: order, spacers, types, passwords and limits.',
          'Shows who is in which channel, with groups and badges, as far as the server lists them.',
        ])
          _FactRow(
            icon: Icons.check_rounded,
            color: scheme.primary,
            text: line,
            scheme: scheme,
          ),
        const SizedBox(height: VoxiSpacing.m),
        for (final String line in const <String>[
          'No voice: speaking and listening come with the milestone after this one.',
          'No switching channels: the app stays in the channel the server puts it in.',
          'No server password, and no icons or badge images: they are files the server keeps.',
        ])
          _FactRow(
            icon: Icons.remove_rounded,
            color: scheme.onSurfaceVariant,
            text: line,
            scheme: scheme,
          ),
        const SizedBox(height: VoxiSpacing.xl),
        Row(
          children: <Widget>[
            const StatusChip(status: HonestStatus.partiallyImplemented),
            const SizedBox(width: VoxiSpacing.s),
            Expanded(
              child: Text(
                'Browsing is partially implemented: the tree is real, the rest is not built.',
                style: _style(VoxiType.caption + 1, FontWeight.w500,
                    scheme.onSurfaceVariant),
              ),
            ),
          ],
        ),
      ],
    );
  }

  static ChannelNode? _find(List<ChannelNode> nodes, String id) {
    for (final ChannelNode node in nodes) {
      if (node.id == id) return node;
      final ChannelNode? below = _find(node.children, id);
      if (below != null) return below;
    }
    return null;
  }
}

class _FactRow extends StatelessWidget {
  const _FactRow({
    required this.icon,
    required this.color,
    required this.text,
    required this.scheme,
  });

  final IconData icon;
  final Color color;
  final String text;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: VoxiSpacing.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Icon(icon, size: 14, color: color),
          ),
          const SizedBox(width: VoxiSpacing.s),
          Expanded(
            child: Text(
              text,
              style: _style(VoxiType.body, FontWeight.w400, scheme.onSurface,
                  height: 1.45),
            ),
          ),
        ],
      ),
    );
  }
}

/// The rows the server sent, by name and field names only.
class _LogSheet extends StatelessWidget {
  const _LogSheet({required this.sessions});

  final SessionController sessions;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final List<String> lines = sessions.log;
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.62,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          VoxiSpacing.l,
          0,
          VoxiSpacing.l,
          VoxiSpacing.xl,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    'Connection log',
                    style: _style(
                        VoxiType.section, FontWeight.w700, scheme.onSurface),
                  ),
                ),
                TextButton(
                  onPressed: lines.isEmpty ? null : sessions.clearLog,
                  child: const Text('Clear'),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              lines.isEmpty
                  ? 'Nothing is kept. The log is off by default: turn it on '
                      'under Settings, then connect again.'
                  : 'It names the rows the server sends and the fields they '
                      'carry, never their values. It is gone when the app closes.',
              style: _style(VoxiType.caption + 1, FontWeight.w400,
                  scheme.onSurfaceVariant,
                  height: 1.5),
            ),
            const SizedBox(height: VoxiSpacing.m),
            Expanded(
              child: lines.isEmpty
                  ? const SizedBox.shrink()
                  : Container(
                      padding: const EdgeInsets.all(VoxiSpacing.m),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(VoxiRadii.m),
                        border: Border.all(color: scheme.outlineVariant),
                      ),
                      child: ListView.builder(
                        itemCount: lines.length,
                        itemBuilder: (BuildContext context, int index) =>
                            Padding(
                          padding: const EdgeInsets.only(bottom: 2),
                          child: Text(
                            lines[index],
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 11.5,
                              height: 1.5,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// What the workspace shows after a failed attempt.
class _FailedWorkspace extends StatelessWidget {
  const _FailedWorkspace({required this.services, this.onConnectRequested});

  final AppServices services;
  final VoidCallback? onConnectRequested;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final SessionController sessions = services.sessions;
    final ServerProfile? profile = sessions.profile;
    return Scaffold(
      appBar: AppBar(title: const Text('Workspace')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: VoxiSpacing.xxl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                width: 76,
                height: 76,
                decoration: BoxDecoration(
                  color: scheme.errorContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.cloud_off_rounded,
                    size: 34, color: scheme.onErrorContainer),
              ),
              const SizedBox(height: VoxiSpacing.xl),
              Text(
                'Could not connect to ${profile?.name ?? 'the server'}',
                textAlign: TextAlign.center,
                style:
                    _style(VoxiType.section, FontWeight.w700, scheme.onSurface),
              ),
              const SizedBox(height: VoxiSpacing.s),
              Text(
                sessions.failure ?? 'The connection failed.',
                textAlign: TextAlign.center,
                style: _style(
                    VoxiType.body, FontWeight.w400, scheme.onSurfaceVariant,
                    height: 1.5),
              ),
              const SizedBox(height: VoxiSpacing.xl),
              FilledButton.icon(
                onPressed:
                    profile == null ? null : () => sessions.connect(profile),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Try again'),
              ),
              const SizedBox(height: VoxiSpacing.xs),
              TextButton(
                onPressed: onConnectRequested,
                child: const Text('Choose another server'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
