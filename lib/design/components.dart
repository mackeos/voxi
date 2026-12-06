import 'package:flutter/material.dart';

import 'tokens.dart';

/// A small tinted pill with a short label: a server group, a badge, a count.
class Tag extends StatelessWidget {
  const Tag(
    this.label, {
    super.key,
    this.icon,
    this.color,
    this.onColor,
    this.emphasized = false,
  });

  final String label;
  final IconData? icon;

  /// The pill's fill; the neutral label color when left out.
  final Color? color;
  final Color? onColor;

  /// Bolder text and a brighter fill, for a label that should be read first.
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final Color fill = color ?? scheme.surfaceContainerHighest;
    final Color ink = onColor ?? scheme.onSurfaceVariant;
    return Container(
      key: key,
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(VoxiRadii.s),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (icon != null) ...<Widget>[
            Icon(icon, size: 11, color: ink),
            const SizedBox(width: 3),
          ],
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: 'Roboto',
              fontSize: 11,
              fontWeight: emphasized ? FontWeight.w700 : FontWeight.w600,
              letterSpacing: 0.1,
              color: ink,
            ),
          ),
        ],
      ),
    );
  }
}

/// A rounded panel that groups content.
class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(VoxiSpacing.l),
    this.onTap,
    this.color,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Material(
      color: color ?? scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(VoxiRadii.l),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// How a [Notice] is tinted.
enum NoticeKind { info, live, warning, danger }

/// A strip that states what is true about a screen or a feature.
class Notice extends StatelessWidget {
  const Notice({
    super.key,
    required this.text,
    this.kind = NoticeKind.info,
    this.icon,
  });

  final String text;
  final NoticeKind kind;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final (Color, Color, IconData) tint = switch (kind) {
      NoticeKind.live => (
          scheme.primaryContainer,
          scheme.onPrimaryContainer,
          Icons.sensors_rounded,
        ),
      NoticeKind.warning => (
          scheme.tertiaryContainer,
          scheme.onTertiaryContainer,
          Icons.info_outline_rounded,
        ),
      NoticeKind.danger => (
          scheme.errorContainer,
          scheme.onErrorContainer,
          Icons.error_outline_rounded,
        ),
      NoticeKind.info => (
          scheme.secondaryContainer,
          scheme.onSecondaryContainer,
          Icons.info_outline_rounded,
        ),
    };
    return Container(
      padding:
          const EdgeInsets.symmetric(horizontal: VoxiSpacing.m, vertical: 10),
      decoration: BoxDecoration(
        color: tint.$1,
        borderRadius: BorderRadius.circular(VoxiRadii.m),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon ?? tint.$3, size: 16, color: tint.$2),
          ),
          const SizedBox(width: VoxiSpacing.s),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontFamily: 'Roboto',
                fontSize: 13,
                height: 1.4,
                fontWeight: FontWeight.w500,
                color: tint.$2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// What a screen says when it has nothing to show yet.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
    this.action,
  });

  final IconData icon;
  final String title;
  final String body;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: VoxiSpacing.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHigh,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 34, color: scheme.primary),
            ),
            const SizedBox(height: VoxiSpacing.xl),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Roboto',
                fontSize: VoxiType.section,
                fontWeight: FontWeight.w700,
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(height: VoxiSpacing.s),
            Text(
              body,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Roboto',
                fontSize: VoxiType.body,
                height: 1.5,
                color: scheme.onSurfaceVariant,
              ),
            ),
            if (action != null) ...<Widget>[
              const SizedBox(height: VoxiSpacing.xl),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}

/// A small uppercase heading above a group of content.
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: VoxiSpacing.s),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(
          fontFamily: 'Roboto',
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.1,
          color: scheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

/// The accent line above the letter of a label or a title.
class AccentBar extends StatelessWidget {
  const AccentBar({super.key, this.width = 36});

  final double width;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Container(
      width: width,
      height: 3,
      decoration: BoxDecoration(
        color: scheme.primary,
        borderRadius: BorderRadius.circular(VoxiRadii.pill),
      ),
    );
  }
}
