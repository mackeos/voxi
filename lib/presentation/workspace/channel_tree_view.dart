import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../design/components.dart';
import '../../design/tokens.dart';
import '../../domain/badges.dart';
import '../../domain/server_tree.dart';
import '../../domain/spacers.dart';

/// Renders the server tree exactly as the server defines it: hierarchy,
/// ordering, names, properties and users.
///
/// Presentation adds indent guides, client-side expand/collapse (visual only
/// — the model keeps every node), a filter that hides what does not match
/// (visual only as well) and state icons; it never re-sorts, re-labels or
/// merges. Spacers render as non-interactive headings and lines in their
/// exact server position: no join affordance, no participant count, no voice
/// controls.
class ChannelTreeView extends StatefulWidget {
  const ChannelTreeView({
    super.key,
    required this.tree,
    this.initiallyExpanded = true,
    this.filter = '',
    this.bringIntoView,
    this.onChannelTap,
    this.onUserTap,
  });

  final ServerTree tree;
  final bool initiallyExpanded;

  /// Shown channels are those whose name, or the name of someone in them,
  /// contains this text; their parents stay visible for context.
  final String filter;

  /// The channel that is brought into view when the tree first appears, such
  /// as the one the app's own client is in. A server can have more channels
  /// than fit on a screen.
  final String? bringIntoView;
  final void Function(ChannelNode node)? onChannelTap;
  final void Function(UserEntry user)? onUserTap;

  @override
  State<ChannelTreeView> createState() => _ChannelTreeViewState();
}

class _ChannelTreeViewState extends State<ChannelTreeView> {
  late Set<String> _collapsed = <String>{};

  /// Marks the row that is brought into view.
  final GlobalKey _anchor = GlobalKey();
  bool _anchored = false;

  /// Where the anchored row is in the list, so that it can be reached
  /// before the list has built it.
  int? _anchorIndex;
  final ScrollController _scroll = ScrollController();

  /// Rows differ in height: this is only used to reach the anchored row.
  static const double _estimatedRowHeight = 44;

  @override
  void initState() {
    super.initState();
    if (!widget.initiallyExpanded) {
      _collapsed = _allParents(widget.tree.roots);
    }
    _scheduleReveal();
  }

  @override
  void didUpdateWidget(ChannelTreeView oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The tree of a live connection arrives after the view first appears.
    if (!identical(oldWidget.tree, widget.tree)) _scheduleReveal();
  }

  void _scheduleReveal() {
    WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
  }

  /// Scrolls the anchored channel to the upper third of the viewport, so that
  /// the people in it and what lies below stay visible.
  void _reveal() {
    final String? id = widget.bringIntoView;
    if (id == null || _anchored || !mounted) return;
    // The list builds lazily, so a row far down does not exist yet. Go to
    // where the row is counted to be and place it exactly once it is built.
    if (_anchor.currentContext == null) {
      final int? index = _anchorIndex;
      if (index == null || !_scroll.hasClients) return;
      _scroll.jumpTo(
          index * _estimatedRowHeight > _scroll.position.maxScrollExtent
              ? _scroll.position.maxScrollExtent
              : index * _estimatedRowHeight);
      WidgetsBinding.instance.addPostFrameCallback((_) => _place());
      return;
    }
    _place();
  }

  /// Scrolls the anchored channel to the upper third of the viewport, so that
  /// the people in it and what lies below stay visible.
  void _place() {
    final BuildContext? target = _anchor.currentContext;
    if (target == null || _anchored || !mounted) return;
    _anchored = true;
    Scrollable.ensureVisible(
      target,
      alignment: 0.3,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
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
      if (!_collapsed.remove(id)) _collapsed.add(id);
    });
  }

  @override
  Widget build(BuildContext context) {
    final String query = widget.filter.trim().toLowerCase();
    final Set<String> shown =
        query.isEmpty ? const <String>{} : _matching(widget.tree.roots, query);
    final List<Widget> rows = <Widget>[];
    _addRows(widget.tree.roots, 0, query, shown, rows);
    // Built lazily: a public server has more than a hundred top-level
    // channels, and typing in the filter rebuilds this list.
    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.only(bottom: VoxiSpacing.xxl),
      itemCount: rows.length,
      itemBuilder: (BuildContext context, int index) => rows[index],
    );
  }

  /// The ids of the channels that match [query] or lead to one that does.
  static Set<String> _matching(List<ChannelNode> nodes, String query) {
    final Set<String> ids = <String>{};
    for (final ChannelNode node in nodes) {
      final Set<String> below = _matching(node.children, query);
      final bool itself = node.name.toLowerCase().contains(query) ||
          node.users
              .any((UserEntry user) => user.name.toLowerCase().contains(query));
      if (itself || below.isNotEmpty) {
        ids
          ..addAll(below)
          ..add(node.id);
      }
    }
    return ids;
  }

  void _addRows(
    List<ChannelNode> channels,
    int depth,
    String query,
    Set<String> shown,
    List<Widget> out,
  ) {
    for (final ChannelNode node in channels) {
      if (query.isNotEmpty && !shown.contains(node.id)) continue;
      if (node.isSpacer) {
        // Spacers never collapse, join or gate visibility; children under a
        // spacer would still render (defensive; servers do not nest them).
        // While a filter is active they are left out: they are decoration.
        if (query.isEmpty) {
          out.add(_SpacerRow(
              key: ValueKey<String>('spacer-${node.id}'),
              depth: depth,
              node: node));
        }
        _addRows(node.children, depth, query, shown, out);
        continue;
      }
      // A filtered tree is shown open, so that what matches can be seen.
      final bool expanded = query.isNotEmpty || !_collapsed.contains(node.id);
      final Widget row = _ChannelRow(
        key: ValueKey<String>('channel-${node.id}'),
        depth: depth,
        node: node,
        expanded: expanded,
        isOwn: node.users.any((UserEntry user) => user.isSelf),
        onToggle: node.children.isEmpty ? null : () => _toggle(node.id),
        onTap: widget.onChannelTap == null
            ? null
            : () => widget.onChannelTap!(node),
      );
      if (node.id == widget.bringIntoView) {
        _anchorIndex = out.length;
        out.add(KeyedSubtree(key: _anchor, child: row));
      } else {
        out.add(row);
      }
      if (expanded) {
        for (final UserEntry user in node.users) {
          out.add(
            _UserRow(
              key: ValueKey<String>('user-${node.id}-${user.id}-${user.name}'),
              depth: depth + 1,
              user: user,
              onTap: widget.onUserTap == null
                  ? null
                  : () => widget.onUserTap!(user),
            ),
          );
        }
        _addRows(node.children, depth + 1, query, shown, out);
      }
    }
  }
}

/// Where content starts at [depth].
double _indent(int depth) => VoxiSpacing.m + depth * VoxiTree.indentPerLevel;

/// The column before a channel's icon: a hairline for each level of depth.
class _IndentGuides extends StatelessWidget {
  const _IndentGuides({required this.depth, required this.height});

  final int depth;
  final double height;

  @override
  Widget build(BuildContext context) {
    if (depth == 0) return const SizedBox(width: VoxiSpacing.m);
    return SizedBox(
      width: _indent(depth),
      height: height,
      child: CustomPaint(
        painter: _GuidePainter(
          depth,
          Theme.of(context).colorScheme.outlineVariant,
        ),
      ),
    );
  }
}

class _GuidePainter extends CustomPainter {
  const _GuidePainter(this.depth, this.color);

  final int depth;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    // One line in the middle of every level but the innermost, which is
    // where the row's own content begins.
    for (var level = 1; level < depth; level++) {
      final double x = VoxiSpacing.m + (level - 0.5) * VoxiTree.indentPerLevel;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
  }

  @override
  bool shouldRepaint(_GuidePainter oldDelegate) =>
      oldDelegate.depth != depth || oldDelegate.color != color;
}

IconData _typeIcon(ChannelType type) => switch (type) {
      ChannelType.permanent => Icons.push_pin_rounded,
      ChannelType.semiPermanent => Icons.push_pin_outlined,
      ChannelType.temporary => Icons.history_toggle_off_rounded,
      ChannelType.unknown => Icons.help_outline_rounded,
    };

/// What a channel's icon says about it.
String typeName(ChannelType type) => switch (type) {
      ChannelType.permanent => 'Permanent channel',
      ChannelType.semiPermanent => 'Semi-permanent channel',
      ChannelType.temporary => 'Temporary channel',
      ChannelType.unknown => 'Channel of unknown type',
    };

/// How long [millis] is, in words.
String formatDuration(int millis) {
  final Duration duration = Duration(milliseconds: millis);
  if (duration.inHours >= 1) return '${duration.inHours} h';
  if (duration.inMinutes >= 1) return '${duration.inMinutes} min';
  return '${duration.inSeconds} s';
}

/// The flag emoji of a two-letter country code, or empty.
String flagEmoji(String code) {
  if (code.length != 2) return '';
  final StringBuffer out = StringBuffer();
  for (final int rune in code.runes) {
    final int letter;
    if (rune >= 0x41 && rune <= 0x5A) {
      letter = rune - 0x41;
    } else if (rune >= 0x61 && rune <= 0x7A) {
      letter = rune - 0x61;
    } else {
      return '';
    }
    out.writeCharCode(0x1F1E6 + letter);
  }
  return out.toString();
}

/// A circle with the first letter of [name], in a color that follows from
/// the name, so the same person keeps the same color.
class UserAvatar extends StatelessWidget {
  const UserAvatar({
    super.key,
    required this.name,
    this.isSelf = false,
    this.talking = false,
    this.size = 30,
  });

  final String name;
  final bool isSelf;
  final bool talking;
  final double size;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final bool dark = Theme.of(context).brightness == Brightness.dark;
    final int hash = Object.hashAll(name.codeUnits);
    final double hue = (hash % 360).toDouble();
    final Color background = isSelf
        ? scheme.primaryContainer
        : HSLColor.fromAHSL(1, hue, dark ? 0.42 : 0.58, dark ? 0.24 : 0.88)
            .toColor();
    final Color ink = isSelf
        ? scheme.onPrimaryContainer
        : HSLColor.fromAHSL(1, hue, dark ? 0.62 : 0.58, dark ? 0.80 : 0.30)
            .toColor();
    final String letter =
        name.isEmpty ? '?' : String.fromCharCode(name.runes.first);
    return AnimatedContainer(
      duration: VoxiMotion.quick,
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: background,
        shape: BoxShape.circle,
        border: Border.all(
          width: 2,
          color: talking
              ? scheme.primary
              : (isSelf ? scheme.primary.withAlpha(140) : Colors.transparent),
        ),
      ),
      child: Center(
        child: Text(
          letter,
          style: TextStyle(
            fontFamily: 'Roboto',
            fontSize: size * 0.44,
            fontWeight: FontWeight.w700,
            color: ink,
          ),
        ),
      ),
    );
  }
}

class _ChannelRow extends StatelessWidget {
  const _ChannelRow({
    super.key,
    required this.depth,
    required this.node,
    required this.expanded,
    required this.isOwn,
    required this.onToggle,
    required this.onTap,
  });

  final int depth;
  final ChannelNode node;
  final bool expanded;

  /// The channel the app's own client is in, marked with a soft tint.
  final bool isOwn;
  final VoidCallback? onToggle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final bool hasChildren = node.children.isNotEmpty;
    final bool dark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: isOwn
          ? scheme.primaryContainer.withAlpha(dark ? 46 : 110)
          : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Row(
          children: <Widget>[
            _IndentGuides(depth: depth, height: 44),
            SizedBox(
              width: VoxiTree.chevronWidth,
              height: 44,
              child: hasChildren
                  ? IconButton(
                      padding: EdgeInsets.zero,
                      iconSize: 22,
                      constraints:
                          const BoxConstraints.tightFor(width: 28, height: 44),
                      onPressed: onToggle,
                      tooltip: expanded ? 'Collapse' : 'Expand',
                      icon: AnimatedRotation(
                        turns: expanded ? 0 : -0.25,
                        duration: VoxiMotion.quick,
                        child: const Icon(Icons.expand_more_rounded),
                      ),
                    )
                  : null,
            ),
            Icon(
              _typeIcon(node.type),
              size: 17,
              color: scheme.onSurfaceVariant,
              semanticLabel: typeName(node.type),
            ),
            const SizedBox(width: VoxiSpacing.s),
            if (node.isDefault) ...<Widget>[
              Icon(Icons.home_rounded,
                  size: 15,
                  color: scheme.primary,
                  semanticLabel: 'default channel'),
              const SizedBox(width: VoxiSpacing.xs),
            ],
            Expanded(
              child: Text(
                node.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'Roboto',
                  fontSize: VoxiType.body,
                  fontWeight: FontWeight.w500,
                  color: scheme.onSurface,
                ),
              ),
            ),
            if (node.hasPassword) ...<Widget>[
              Icon(Icons.key_rounded,
                  size: 17,
                  color: scheme.tertiary,
                  semanticLabel: 'password protected'),
              const SizedBox(width: 6),
            ],
            _CountPill(users: node.users.length, limit: node.userLimit),
            const SizedBox(width: VoxiSpacing.m),
          ],
        ),
      ),
    );
  }
}

/// How many people are in a channel, and the channel's limit if it has one.
class _CountPill extends StatelessWidget {
  const _CountPill({required this.users, required this.limit});

  final int users;
  final int? limit;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final String label = limit == null ? '$users' : '$users / $limit';
    return Semantics(
      label: limit == null
          ? '$users in the channel'
          : '$users of $limit in the channel',
      excludeSemantics: true,
      child: Container(
        padding:
            const EdgeInsets.symmetric(horizontal: VoxiSpacing.s, vertical: 2),
        decoration: BoxDecoration(
          color: users > 0
              ? scheme.primaryContainer
              : scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(VoxiRadii.s),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: 'Roboto',
            fontSize: VoxiType.caption,
            fontWeight: FontWeight.w700,
            color:
                users > 0 ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

/// The icons that say what state a user is in.
List<(IconData, String, Color)> userStates(
        UserEntry user, ColorScheme scheme) =>
    [
      if (user.inputMuted)
        (Icons.mic_off_rounded, 'microphone off', scheme.onSurfaceVariant),
      if (user.outputMuted)
        (Icons.volume_off_rounded, 'speakers off', scheme.onSurfaceVariant),
      if (user.mutedByChannel)
        (
          Icons.voice_over_off_outlined,
          'cannot talk in this channel',
          scheme.tertiary
        ),
      if (user.away) (Icons.bedtime_outlined, 'away', scheme.onSurfaceVariant),
      if (user.isRecording)
        (Icons.fiber_manual_record_rounded, 'recording', scheme.error),
      if (user.isChannelCommander)
        (Icons.stars_rounded, 'channel commander', scheme.primary),
      if (user.isPrioritySpeaker)
        (Icons.campaign_rounded, 'priority speaker', scheme.primary),
    ];

class _UserRow extends StatelessWidget {
  const _UserRow({
    super.key,
    required this.depth,
    required this.user,
    required this.onTap,
  });

  final int depth;
  final UserEntry user;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final List<(IconData, String, Color)> states = userStates(user, scheme);
    final List<Widget> tags = <Widget>[
      if (user.channelGroup.isNotEmpty)
        Tag(
          user.channelGroup,
          color: scheme.tertiaryContainer,
          onColor: scheme.onTertiaryContainer,
        ),
      // A person on a public server can be in a dozen groups; three are
      // shown and the rest are counted.
      for (final String group in user.serverGroups.take(3)) Tag(group),
      if (user.serverGroups.length > 3) Tag('+${user.serverGroups.length - 3}'),
      for (final ClientBadge badge in user.shownBadges)
        Tag(
          badge.name,
          icon: Icons.shield_rounded,
          color: scheme.secondaryContainer,
          onColor: scheme.onSecondaryContainer,
        ),
    ];
    final String flag = flagEmoji(user.country);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          _indent(depth),
          VoxiSpacing.s,
          VoxiSpacing.m,
          VoxiSpacing.s,
        ),
        child: Row(
          children: <Widget>[
            SizedBox(
              width: VoxiTree.chevronWidth,
              child: Icon(Icons.subdirectory_arrow_right_rounded,
                  size: 16, color: scheme.outline),
            ),
            UserAvatar(
              name: user.name,
              isSelf: user.isSelf,
              talking: user.talking,
            ),
            const SizedBox(width: VoxiSpacing.s + 2),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Flexible(
                        child: Text(
                          user.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Roboto',
                            fontSize: VoxiType.body,
                            fontWeight:
                                user.isSelf ? FontWeight.w700 : FontWeight.w500,
                            color:
                                user.isSelf ? scheme.primary : scheme.onSurface,
                          ),
                        ),
                      ),
                      if (user.isSelf) ...<Widget>[
                        const SizedBox(width: 6),
                        const Tag('you', emphasized: true),
                      ],
                      if (flag.isNotEmpty) ...<Widget>[
                        const SizedBox(width: 6),
                        Text(flag, style: const TextStyle(fontSize: 13)),
                      ],
                    ],
                  ),
                  if (tags.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: VoxiSpacing.xs),
                      child: Wrap(
                        spacing: VoxiSpacing.xs,
                        runSpacing: VoxiSpacing.xs,
                        children: tags,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: VoxiSpacing.xs),
            // Three state icons fit; a fourth is counted.
            for (final (IconData icon, String label, Color color)
                in states.take(3))
              Padding(
                padding: const EdgeInsets.only(left: VoxiSpacing.xs),
                child: Icon(icon, size: 15, color: color, semanticLabel: label),
              ),
            if (states.length > 3)
              Padding(
                padding: const EdgeInsets.only(left: VoxiSpacing.xs),
                child: Text(
                  '+${states.length - 3}',
                  style: TextStyle(
                    fontFamily: 'Roboto',
                    fontSize: VoxiType.caption,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SpacerRow extends StatelessWidget {
  const _SpacerRow({super.key, required this.depth, required this.node});

  final int depth;
  final ChannelNode node;

  @override
  Widget build(BuildContext context) {
    final SpacerPresentation presentation = recognizeSpacer(node.name)!;
    return Semantics(
      label: 'spacer',
      excludeSemantics: true,
      child: Padding(
        padding: EdgeInsets.only(
          left: _indent(depth) + VoxiTree.chevronWidth,
          right: VoxiSpacing.m,
        ),
        child: _content(presentation, Theme.of(context).colorScheme),
      ),
    );
  }

  Widget _content(SpacerPresentation presentation, ColorScheme scheme) {
    switch (presentation.style) {
      case SpacerStyle.alignedLabel:
        final String label = presentation.label ?? '';
        if (label.isEmpty) return const SizedBox(height: 18);
        final TextAlign align = switch (presentation.alignment) {
          SpacerAlignment.center => TextAlign.center,
          SpacerAlignment.right => TextAlign.end,
          _ => TextAlign.start,
        };
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.clip,
            textAlign: align,
            style: TextStyle(
              fontFamily: 'Roboto',
              fontSize: 13,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
              color: scheme.onSurfaceVariant,
            ),
          ),
        );
      case SpacerStyle.solidLine:
      case SpacerStyle.dashLine:
      case SpacerStyle.dotLine:
      case SpacerStyle.dashDotLine:
      case SpacerStyle.dashDotDotLine:
        return _SpacerLine(presentation.style);
      case SpacerStyle.fill:
        return _FillingText(presentation.label ?? '');
    }
  }
}

/// A line across the row, in the style the server asked for.
class _SpacerLine extends StatelessWidget {
  const _SpacerLine(this.style);

  final SpacerStyle style;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 30,
      child: CustomPaint(
        painter: _LinePainter(style, Theme.of(context).colorScheme.outline),
      ),
    );
  }
}

class _LinePainter extends CustomPainter {
  const _LinePainter(this.style, this.color);

  final SpacerStyle style;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final double y = size.height / 2;
    final Paint paint = Paint()
      ..color = color
      ..strokeWidth = style == SpacerStyle.solidLine ? 2 : 1.6
      ..strokeCap = StrokeCap.round;
    switch (style) {
      case SpacerStyle.solidLine:
        canvas.drawLine(
            Offset.zero.translate(0, y), Offset(size.width, y), paint);
      case SpacerStyle.dashLine:
        _pattern(canvas, paint, y, size.width, const <double>[8, 5]);
      case SpacerStyle.dotLine:
        _pattern(canvas, paint, y, size.width, const <double>[0.1, 6]);
      case SpacerStyle.dashDotLine:
        _pattern(canvas, paint, y, size.width, const <double>[10, 4, 0.1, 4]);
      case SpacerStyle.dashDotDotLine:
        _pattern(canvas, paint, y, size.width,
            const <double>[10, 4, 0.1, 4, 0.1, 4]);
      case SpacerStyle.alignedLabel:
      case SpacerStyle.fill:
        break;
    }
  }

  /// Draws runs and gaps of the given lengths, starting with a run.
  void _pattern(Canvas canvas, Paint paint, double y, double width,
      List<double> pattern) {
    double x = 0;
    int i = 0;
    while (x < width) {
      final double end = math.min(x + pattern[i % pattern.length], width);
      if (i.isEven) canvas.drawLine(Offset(x, y), Offset(end, y), paint);
      x = end;
      i++;
    }
  }

  @override
  bool shouldRepaint(_LinePainter oldDelegate) =>
      oldDelegate.style != style || oldDelegate.color != color;
}

/// A server's own characters, repeated until the row is full.
class _FillingText extends StatelessWidget {
  const _FillingText(this.pattern);

  final String pattern;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final TextStyle style = TextStyle(
      fontFamily: 'Roboto',
      fontSize: 13,
      height: 1.6,
      color: scheme.onSurfaceVariant.withAlpha(170),
    );
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double one = _width(pattern, style);
        final int count =
            one <= 0 ? 1 : (constraints.maxWidth / one).ceil() + 1;
        return Text(
          pattern * count,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.clip,
          style: style,
        );
      },
    );
  }

  static double _width(String text, TextStyle style) {
    final TextPainter painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    return painter.width;
  }
}
