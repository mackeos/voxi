import 'package:flutter/material.dart';

import '../../design/status.dart';
import '../../design/tokens.dart';

/// Placeholder screens for the three areas whose interactive behavior arrives
/// with later milestones. Each carries its honest status label; the copy
/// states what will exist here and when.

class ConnectionsScreen extends StatelessWidget {
  const ConnectionsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const _PlaceholderScaffold(
      title: 'Connections',
      headline: 'Server profiles, bookmarks and quick connect',
      body:
          'This area collects server profiles, bookmarks and quick connect. '
          'The persistence schema for profiles and bookmarks (v1) already '
          'exists; interactive editing and stored connections arrive with the '
          'M1 protocol core, when a profile can actually open a session.',
      status: HonestStatus.placeholder,
    );
  }
}

class IdentitiesScreen extends StatelessWidget {
  const IdentitiesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const _PlaceholderScaffold(
      title: 'Identities',
      headline: 'TeamSpeak identities and their security levels',
      body:
          'Identities are ECDSA keypairs; private keys will live in the '
          'Android Keystore and never in SQL. Generation, import and export '
          'with round-trip tests are scheduled for M2, together with the '
          'warning flow a leaked identity requires.',
      status: HonestStatus.placeholder,
    );
  }
}

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const _PlaceholderScaffold(
      title: 'Settings',
      headline: 'Connection, audio and appearance settings',
      body:
          'Settings complete in M4 with connection behavior, audio routing '
          'and notification surfaces. Display preferences already have a '
          'persisted key-value table in schema v1.',
      status: HonestStatus.placeholder,
    );
  }
}

class _PlaceholderScaffold extends StatelessWidget {
  const _PlaceholderScaffold({
    required this.title,
    required this.headline,
    required this.body,
    required this.status,
  });

  final String title;
  final String headline;
  final String body;
  final HonestStatus status;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: <Widget>[
          Padding(
            padding: const EdgeInsets.only(right: VoxiSpacing.m),
            child: Center(child: StatusChip(status: status)),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(VoxiSpacing.l),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              headline,
              style: TextStyle(
                fontSize: VoxiType.title,
                fontWeight: FontWeight.w600,
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(height: VoxiSpacing.m),
            Text(
              body,
              style: TextStyle(
                fontSize: VoxiType.body,
                height: 1.5,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
