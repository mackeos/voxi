import 'package:flutter/material.dart';

import '../../design/tokens.dart';
import '../../domain/server_tree.dart';
import '../../domain/spacers.dart';

/// Renders the server tree exactly as the server defines it: hierarchy,
/// ordering, names, properties and users. Presentation adds indent guides,
/// client-side expand/collapse (visual only — the model keeps every node) and
/// state icons; it never re-sorts, re-labels or merges. Spacers render as
/// non-interactive separators and headings in their exact server position:
/// no join affordance, no participant count, no voice controls.
class ChannelTreeView extends StatefulWidget {
  const ChannelTreeView({
    super.key,
    required this.tree,
    this.initiallyExpanded = true,
  });

  final ServerTree tree;
  final bool initiallyExpanded;

  @override
  State<ChannelTreeView> createState() => _ChannelTreeViewState();
}

class _ChannelTreeViewState extends State<ChannelTreeView> {
  late Set<String> _collapsed = <String>{};

  @override
  void initState() {
    super.initState();
    if (!widget.initiallyExpanded) {
      _collapsed = _allParents(widget.tree.roots);
    }
  }

  static Set<String> _allParents(List<ChannelNode> nodes) {
    final Set<String> result = <String>{};
    void walk(List<ChannelNode> list) {
      for (final ChannelNode node in list) {
        if (node.children.isNotEmpty) {
          result.add(node.id);
          walk(node.children);
        }
      }
    }
    walk(nodes);
    return result;
  }

  void _toggle(String id) {
    setState(() {
      if (_collapsed.contains(id)) {
        _collapsed.remove(id);
      } else {
        _collapsed.add(id);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final List<Widget> rows = <Widget>[];
    _addChannelRows(context, widget.tree.roots, 0, rows);
    return ListView(children: rows);
  }

  void _addChannelRows(
    BuildContext context,
    List<ChannelNode> channels,
    int depth,
    List<Widget> out,
  ) {
    for (final ChannelNode node in channels) {
      if (node.isSpacer) {
        // Spacers never collapse, join or gate visibility; children under a
        // spacer would still render (defensive; servers do not nest them).
        out.add(_SpacerRow(depth: depth, node: node));
        _addChannelRows(context, node.children, depth, out);
        continue;
      }
      final bool expanded = !_collapsed.contains(node.id);
      out.add(
        _ChannelRow(
          depth: depth,
          node: node,
          expanded: expanded,
          onToggle: node.children.isEmpty ? null : () => _toggle(node.id),
        ),
      );
      if (expanded) {
        for (final UserEntry user in node.users) {
          out.add(_UserRow(depth: depth + 1, user: user));
        }
        _addChannelRows(context, node.children, depth + 1, out);
      }
    }
  }
}

double _indent(int depth) =>
    VoxiSpacing.l + depth * VoxiTree.indentPerLevel;

IconData _typeIcon(ChannelType type) => switch (type) {
      ChannelType.permanent => Icons.home_outlined,
      ChannelType.semiPermanent => Icons.meeting_room_outlined,
      ChannelType.temporary => Icons.schedule_outlined,
      ChannelType.unknown => Icons.help_outline,
    };

String _countLabel(ChannelNode node) {
  if (node.userLimit == null) return '${node.users.length}';
  return '${node.users.length} / ${node.userLimit}';
}

class _ChannelRow extends StatelessWidget {
  const _ChannelRow({
    required this.depth,
    required this.node,
    required this.expanded,
    required this.onToggle,
  });

  final int depth;
  final ChannelNode node;
  final bool expanded;
  final VoidCallback? onToggle;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onToggle,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          _indent(depth),
          VoxiSpacing.s,
          VoxiSpacing.m,
          VoxiSpacing.s,
        ),
        child: Row(
          children: <Widget>[
            Icon(
              _typeIcon(node.type),
              size: 20,
              color: scheme.primary,
              semanticLabel: node.type.name,
            ),
            const SizedBox(width: VoxiSpacing.s),
            Expanded(
              child: Text(
                node.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: VoxiType.body, color: scheme.onSurface),
              ),
            ),
            if (node.hasPassword)
              Padding(
                padding: const EdgeInsets.only(left: VoxiSpacing.s),
                child: Icon(
                  Icons.lock_outline,
                  size: 16,
                  color: scheme.onSurfaceVariant,
                  semanticLabel: 'password protected',
                ),
              ),
            const SizedBox(width: VoxiSpacing.s),
            Text(
              _countLabel(node),
              style: TextStyle(
                fontSize: VoxiType.caption,
                color: scheme.onSurfaceVariant,
              ),
            ),
            if (node.children.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(left: VoxiSpacing.xs),
                child: Icon(
                  expanded ? Icons.expand_less : Icons.expand_more,
                  size: 20,
                  color: scheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _UserRow extends StatelessWidget {
  const _UserRow({required this.depth, required this.user});

  final int depth;
  final UserEntry user;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final List<Widget> states = <Widget>[
      if (user.inputMuted)
        Icon(Icons.mic_off_outlined, size: 14, color: scheme.onSurfaceVariant,
            semanticLabel: 'input muted'),
      if (user.outputMuted)
        Icon(Icons.volume_off_outlined, size: 14, color: scheme.onSurfaceVariant,
            semanticLabel: 'output muted'),
      if (user.away)
        Icon(Icons.do_not_disturb_on_outlined, size: 14, color: scheme.onSurfaceVariant,
            semanticLabel: 'away'),
    ];
    return Padding(
      padding: EdgeInsets.fromLTRB(
        _indent(depth) + VoxiSpacing.xl,
        VoxiSpacing.xs,
        VoxiSpacing.m,
        VoxiSpacing.xs,
      ),
      child: Row(
        children: <Widget>[
          Icon(
            Icons.person_outline,
            size: 18,
            color: user.talking ? scheme.primary : scheme.onSurfaceVariant,
          ),
          const SizedBox(width: VoxiSpacing.s),
          Expanded(
            child: Text(
              user.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: VoxiType.body,
                color: user.talking ? scheme.primary : scheme.onSurfaceVariant,
              ),
            ),
          ),
          ...states.map(
            (Widget icon) => Padding(
              padding: const EdgeInsets.only(left: VoxiSpacing.xs),
              child: icon,
            ),
          ),
        ],
      ),
    );
  }
}

class _SpacerRow extends StatelessWidget {
  const _SpacerRow({required this.depth, required this.node});

  final int depth;
  final ChannelNode node;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final SpacerPresentation presentation = recognizeSpacer(node.name)!;
    final EdgeInsets padding = EdgeInsets.fromLTRB(
      _indent(depth),
      VoxiSpacing.xs,
      VoxiSpacing.l,
      VoxiSpacing.xs,
    );
    return Semantics(
      label: 'spacer',
      excludeSemantics: true,
      child: Padding(
        padding: padding,
        child: _spacerContent(presentation, scheme),
      ),
    );
  }

  Widget _spacerContent(SpacerPresentation presentation, ColorScheme scheme) {
    if (presentation.style == SpacerStyle.alignedLabel) {
      final String label = presentation.label ?? '';
      if (label.isEmpty) {
        return Container(
          height: 1,
          color: scheme.outlineVariant,
          margin: const EdgeInsets.symmetric(horizontal: VoxiSpacing.l),
        );
      }
      return Align(
        alignment: _rowAlignment(presentation.alignment),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: _textAlignment(presentation.alignment),
          style: TextStyle(
            fontSize: VoxiType.caption,
            fontWeight: FontWeight.w600,
            letterSpacing: 1.2,
            color: scheme.onSurfaceVariant,
          ),
        ),
      );
    }
    if (presentation.style == SpacerStyle.solidLine) {
      return Container(height: 2, color: scheme.outlineVariant);
    }
    if (presentation.style == SpacerStyle.fill) {
      return Text(
        (presentation.label ?? '') * 24,
        maxLines: 1,
        overflow: TextOverflow.clip,
        style: TextStyle(fontSize: VoxiType.caption, color: scheme.outlineVariant),
      );
    }
    // Decorative dash/dot line styles.
    return Text(
      fillerPattern(presentation.style),
      maxLines: 1,
      overflow: TextOverflow.clip,
      style: TextStyle(fontSize: VoxiType.caption, color: scheme.outlineVariant),
    );
  }

  Alignment _rowAlignment(SpacerAlignment? alignment) => switch (alignment) {
        SpacerAlignment.center => Alignment.center,
        SpacerAlignment.right => Alignment.centerRight,
        _ => Alignment.centerLeft,
      };

  TextAlign _textAlignment(SpacerAlignment? alignment) => switch (alignment) {
        SpacerAlignment.center => TextAlign.center,
        SpacerAlignment.right => TextAlign.right,
        _ => TextAlign.left,
      };
}
