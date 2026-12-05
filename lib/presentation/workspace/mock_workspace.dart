import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../../design/status.dart';
import '../../design/tokens.dart';
import '../../domain/server_tree.dart';
import 'channel_tree_view.dart';

/// M0 deliverable: a clearly labeled mock workspace driven by JSON fixtures.
/// Nothing here connects to a server — the protocol core lands in M1 — and
/// the screen carries its honest status label at all times.
class MockWorkspaceScreen extends StatefulWidget {
  const MockWorkspaceScreen({super.key});

  @override
  State<MockWorkspaceScreen> createState() => _MockWorkspaceScreenState();
}

class _MockWorkspaceScreenState extends State<MockWorkspaceScreen> {
  // The future is created once in state: creating it inside build() would
  // re-fire the FutureBuilder on every rebuild and loop forever.
  late final Future<ServerTree> _treeFuture = _loadTree();

  Future<ServerTree> _loadTree() async {
    final String raw =
        await rootBundle.loadString('assets/fixtures/tree_deep.json');
    return ServerTreeParser.parse(jsonDecode(raw) as Map<String, dynamic>);
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Workspace'),
        actions: const <Widget>[Padding(
          padding: EdgeInsets.only(right: VoxiSpacing.m),
          child: Center(child: StatusChip(status: HonestStatus.mocked)),
        )],
      ),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(
              VoxiSpacing.l,
              VoxiSpacing.m,
              VoxiSpacing.l,
              VoxiSpacing.m,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Icon(Icons.info_outline, size: 18, color: scheme.primary),
                const SizedBox(width: VoxiSpacing.s),
                Expanded(
                  child: Text(
                    'Mock workspace — design preview with fixture data. '
                    'No real server connection yet; the protocol core lands '
                    'in M1 (read-only browsing), voice in M3.',
                    style: TextStyle(
                      fontSize: VoxiType.caption,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: FutureBuilder<ServerTree>(
              future: _treeFuture,
              builder: (BuildContext context, AsyncSnapshot<ServerTree> snap) {
                if (snap.hasError) {
                  return Center(child: Text('Fixture failed to load: ${snap.error}'));
                }
                if (!snap.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                return ChannelTreeView(tree: snap.data!);
              },
            ),
          ),
        ],
      ),
    );
  }
}
