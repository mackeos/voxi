import 'dart:async';

import 'package:drift/drift.dart' show OrderingTerm;
import 'package:flutter/material.dart';

import '../../app/services.dart';
import '../../design/components.dart';
import '../../design/status.dart';
import '../../design/tokens.dart';
import '../../persistence/schema.dart';
import '../../persistence/stores.dart';
import '../../session/session_controller.dart';
import '../workspace/channel_tree_view.dart';

/// The servers the user has saved, and the way to add one.
class ConnectionsScreen extends StatelessWidget {
  const ConnectionsScreen({
    super.key,
    required this.services,
    this.onConnectStarted,
    this.onOpenWorkspace,
  });

  final AppServices services;

  /// Called once a connection to a server has been asked for: the connection
  /// is then followed in the workspace.
  final VoidCallback? onConnectStarted;

  /// Called to see the server the app is connected to.
  final VoidCallback? onOpenWorkspace;

  Future<void> _connect(ServerProfile profile) async {
    unawaited(services.sessions.connect(profile));
    onConnectStarted?.call();
  }

  @override
  Widget build(BuildContext context) {
    final AppDatabase database = services.database;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Connections'),
        actions: <Widget>[
          const Padding(
            padding: EdgeInsets.only(right: VoxiSpacing.m),
            child: Center(
                child: StatusChip(status: HonestStatus.partiallyImplemented)),
          ),
          IconButton(
            tooltip: 'Add server',
            onPressed: () => showProfileEditor(context, services),
            icon: const Icon(Icons.add_rounded),
          ),
          const SizedBox(width: VoxiSpacing.s),
        ],
      ),
      body: StreamBuilder<List<ServerProfile>>(
        stream: (database.select(database.serverProfiles)
              ..orderBy([(ServerProfiles p) => OrderingTerm.asc(p.name)]))
            .watch(),
        builder: (BuildContext context,
            AsyncSnapshot<List<ServerProfile>> snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final List<ServerProfile> profiles = snapshot.data!;
          if (profiles.isEmpty) return _empty(context);
          return ListView(
            padding: const EdgeInsets.fromLTRB(
              VoxiSpacing.l,
              VoxiSpacing.s,
              VoxiSpacing.l,
              VoxiSpacing.xxl,
            ),
            children: <Widget>[
              const Notice(
                kind: NoticeKind.live,
                text: 'This version browses: it joins a server and shows its '
                    'channels as they are now. Voice and switching channels '
                    'come with later milestones.',
              ),
              const SizedBox(height: VoxiSpacing.l),
              for (final ServerProfile profile in profiles)
                Padding(
                  padding: const EdgeInsets.only(bottom: VoxiSpacing.m),
                  child: _ProfileCard(
                    key: ValueKey<int>(profile.id),
                    profile: profile,
                    services: services,
                    onConnect: () => _connect(profile),
                    onOpen: onOpenWorkspace,
                    onEdit: () =>
                        showProfileEditor(context, services, initial: profile),
                    onDelete: () => _delete(context, profile),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _empty(BuildContext context) {
    return EmptyState(
      icon: Icons.dns_outlined,
      title: 'No servers yet',
      body: 'Save a server by its address, then connect to it to see its '
          'channel tree as it is right now.',
      action: FilledButton.icon(
        onPressed: () => showProfileEditor(context, services),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add a server'),
      ),
    );
  }

  Future<void> _delete(BuildContext context, ServerProfile profile) async {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final bool? remove = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Remove this server?'),
        content: Text(
          '"${profile.name}" is removed from this device. '
          'The server itself is not changed.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(
              backgroundColor: scheme.error,
              foregroundColor: scheme.onError,
            ),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (remove != true) return;
    final SessionController sessions = services.sessions;
    if (sessions.profile?.id == profile.id) await sessions.disconnect();
    await deleteProfile(services.database, profile.id);
  }
}

/// One saved server, with what is happening to its connection.
class _ProfileCard extends StatelessWidget {
  const _ProfileCard({
    super.key,
    required this.profile,
    required this.services,
    required this.onConnect,
    required this.onOpen,
    required this.onEdit,
    required this.onDelete,
  });

  final ServerProfile profile;
  final AppServices services;
  final VoidCallback onConnect;
  final VoidCallback? onOpen;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: services.sessions,
      builder: (BuildContext context, Widget? _) {
        final SessionController sessions = services.sessions;
        final bool mine = sessions.profile?.id == profile.id;
        final SessionPhase phase = mine ? sessions.phase : SessionPhase.idle;
        final bool busy = phase == SessionPhase.connecting ||
            phase == SessionPhase.improvingIdentity;
        return Panel(
          padding: const EdgeInsets.fromLTRB(
            VoxiSpacing.l,
            VoxiSpacing.m,
            VoxiSpacing.s,
            VoxiSpacing.m,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  UserAvatar(name: profile.name, size: 40),
                  const SizedBox(width: VoxiSpacing.m),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          profile.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Roboto',
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                            color: scheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${profile.host}:${profile.port}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Roboto',
                            fontSize: VoxiType.caption + 1,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'as ${profile.nickname} · ${_when(phase, profile.lastConnectedAt)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Roboto',
                            fontSize: VoxiType.caption + 1,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: VoxiSpacing.xs),
                  _action(context, phase),
                  PopupMenuButton<String>(
                    tooltip: 'More',
                    icon: const Icon(Icons.more_vert_rounded),
                    onSelected: (String choice) {
                      if (choice == 'edit') onEdit();
                      if (choice == 'remove') onDelete();
                    },
                    itemBuilder: (BuildContext context) =>
                        const <PopupMenuEntry<String>>[
                      PopupMenuItem<String>(value: 'edit', child: Text('Edit')),
                      PopupMenuItem<String>(
                          value: 'remove', child: Text('Remove')),
                    ],
                  ),
                ],
              ),
              if (busy) ...<Widget>[
                const SizedBox(height: VoxiSpacing.s),
                Row(
                  children: <Widget>[
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: VoxiSpacing.s),
                    Expanded(
                      child: Text(
                        sessions.status,
                        style: TextStyle(
                          fontFamily: 'Roboto',
                          fontSize: VoxiType.caption + 1,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              if (phase == SessionPhase.failed) ...<Widget>[
                const SizedBox(height: VoxiSpacing.s),
                Notice(
                  kind: NoticeKind.danger,
                  text: sessions.failure ?? 'The connection failed.',
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _action(BuildContext context, SessionPhase phase) {
    final ButtonStyle compact = FilledButton.styleFrom(
      minimumSize: const Size(0, 40),
      padding: const EdgeInsets.symmetric(horizontal: VoxiSpacing.l),
      visualDensity: VisualDensity.compact,
    );
    return switch (phase) {
      SessionPhase.connected => OutlinedButton.icon(
          style: compact,
          onPressed: onOpen,
          icon: const Icon(Icons.account_tree_rounded, size: 18),
          label: const Text('Browse'),
        ),
      SessionPhase.connecting ||
      SessionPhase.improvingIdentity =>
        OutlinedButton.icon(
          style: compact,
          onPressed: services.sessions.disconnect,
          icon: const Icon(Icons.close_rounded, size: 18),
          label: const Text('Cancel'),
        ),
      _ => FilledButton.icon(
          style: compact,
          onPressed: onConnect,
          icon: const Icon(Icons.login_rounded, size: 18),
          label: const Text('Connect'),
        ),
    };
  }

  /// When the server was last connected to.
  static String _when(SessionPhase phase, DateTime? last) {
    if (phase == SessionPhase.connected) return 'connected now';
    if (last == null) return 'not connected yet';
    final DateTime now = DateTime.now();
    final bool today =
        last.year == now.year && last.month == now.month && last.day == now.day;
    if (today) {
      final String minute = last.minute.toString().padLeft(2, '0');
      return 'connected today at ${last.hour}:$minute';
    }
    return 'connected on ${last.year}-${_two(last.month)}-${_two(last.day)}';
  }

  static String _two(int value) => value.toString().padLeft(2, '0');
}

/// Asks for a server's address, to save a new profile or change one.
Future<void> showProfileEditor(
  BuildContext context,
  AppServices services, {
  ServerProfile? initial,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (BuildContext context) =>
        _ProfileEditor(services: services, initial: initial),
  );
}

class _ProfileEditor extends StatefulWidget {
  const _ProfileEditor({required this.services, this.initial});

  final AppServices services;
  final ServerProfile? initial;

  @override
  State<_ProfileEditor> createState() => _ProfileEditorState();
}

class _ProfileEditorState extends State<_ProfileEditor> {
  final GlobalKey<FormState> _form = GlobalKey<FormState>();
  late final TextEditingController _name =
      TextEditingController(text: widget.initial?.name ?? '');
  late final TextEditingController _host =
      TextEditingController(text: widget.initial?.host ?? '');
  late final TextEditingController _port =
      TextEditingController(text: '${widget.initial?.port ?? 9987}');
  late final TextEditingController _nickname = TextEditingController(
      text: widget.initial?.nickname ?? widget.services.defaultNickname);

  @override
  void dispose() {
    _name.dispose();
    _host.dispose();
    _port.dispose();
    _nickname.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    await saveProfile(
      widget.services.database,
      id: widget.initial?.id,
      name: _name.text.trim(),
      host: _host.text.trim(),
      port: int.parse(_port.text.trim()),
      nickname: _nickname.text.trim(),
    );
    if (!mounted) return;
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final bool editing = widget.initial != null;
    return Padding(
      // Keeps the form above the keyboard.
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          VoxiSpacing.l,
          0,
          VoxiSpacing.l,
          VoxiSpacing.xl,
        ),
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                editing ? 'Edit server' : 'Add a server',
                style: TextStyle(
                  fontFamily: 'Roboto',
                  fontSize: VoxiType.title,
                  fontWeight: FontWeight.w700,
                  height: 1.25,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: VoxiSpacing.xs),
              Text(
                'The address of an existing TeamSpeak 3 or TeaSpeak server. '
                'voxi is a client and does not come with a server. A server '
                'password cannot be given in this version.',
                style: TextStyle(
                  fontFamily: 'Roboto',
                  fontSize: VoxiType.caption + 1,
                  height: 1.5,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: VoxiSpacing.xl),
              TextFormField(
                controller: _name,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(labelText: 'Name'),
                validator: (String? value) => (value ?? '').trim().isEmpty
                    ? 'Give this server a name.'
                    : null,
              ),
              const SizedBox(height: VoxiSpacing.m),
              TextFormField(
                controller: _host,
                textInputAction: TextInputAction.next,
                keyboardType: TextInputType.url,
                autocorrect: false,
                decoration: const InputDecoration(
                  labelText: 'Address',
                  hintText: 'voice.example.com',
                ),
                validator: (String? value) {
                  final String host = (value ?? '').trim();
                  if (host.isEmpty) return 'Enter the address of the server.';
                  if (host.contains(' ') || host.contains('://')) {
                    return 'Only the address, without a scheme.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: VoxiSpacing.m),
              TextFormField(
                controller: _port,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.next,
                decoration:
                    const InputDecoration(labelText: 'Port', hintText: '9987'),
                validator: (String? value) {
                  final int? port = int.tryParse((value ?? '').trim());
                  if (port == null || port < 1 || port > 65535) {
                    return 'A port from 1 to 65535.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: VoxiSpacing.m),
              TextFormField(
                controller: _nickname,
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _save(),
                decoration: const InputDecoration(labelText: 'Nickname'),
                validator: (String? value) => (value ?? '').trim().isEmpty
                    ? 'Enter the name others will see.'
                    : null,
              ),
              const SizedBox(height: VoxiSpacing.xl),
              FilledButton(
                onPressed: _save,
                child: Text(editing ? 'Save changes' : 'Add server'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
