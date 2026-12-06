import 'package:flutter/material.dart';

import 'tokens.dart';

/// The brief's honesty taxonomy, encoded so no feature can ship without an
/// explicit status label: *implemented and tested*, *partially implemented*,
/// *mocked*, *placeholder*. Release notes and screens use the same words.
enum HonestStatus {
  implementedAndTested,
  partiallyImplemented,
  mocked,
  placeholder
}

extension HonestStatusLabel on HonestStatus {
  String get label => switch (this) {
        HonestStatus.implementedAndTested => 'implemented and tested',
        HonestStatus.partiallyImplemented => 'partially implemented',
        HonestStatus.mocked => 'mocked',
        HonestStatus.placeholder => 'placeholder',
      };

  /// One sentence on what the status means, shown where a screen explains
  /// itself.
  String get meaning => switch (this) {
        HonestStatus.implementedAndTested => 'working, and covered by tests',
        HonestStatus.partiallyImplemented =>
          'part of it works; the screen says what does not',
        HonestStatus.mocked => 'shows sample data, nothing is real yet',
        HonestStatus.placeholder => 'not built yet',
      };
}

/// Small pill carrying the honest status of a feature or screen.
class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.status});

  final HonestStatus status;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final (Color, Color) tint = switch (status) {
      HonestStatus.implementedAndTested => (
          scheme.primaryContainer,
          scheme.onPrimaryContainer,
        ),
      HonestStatus.partiallyImplemented => (
          scheme.tertiaryContainer,
          scheme.onTertiaryContainer,
        ),
      HonestStatus.mocked => (
          scheme.secondaryContainer,
          scheme.onSecondaryContainer,
        ),
      HonestStatus.placeholder => (
          scheme.surfaceContainerHighest,
          scheme.onSurfaceVariant,
        ),
    };
    return Container(
      key: ValueKey<HonestStatus>(status),
      padding:
          const EdgeInsets.symmetric(horizontal: VoxiSpacing.s, vertical: 3),
      decoration: BoxDecoration(
        color: tint.$1,
        borderRadius: BorderRadius.circular(VoxiRadii.pill),
      ),
      child: Text(
        status.label.toUpperCase(),
        style: TextStyle(
          fontFamily: 'Roboto',
          fontSize: VoxiType.caption - 1,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.7,
          color: tint.$2,
        ),
      ),
    );
  }
}

/// The status legend, for the About screen: each status with its meaning.
class StatusLegend extends StatelessWidget {
  const StatusLegend({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        for (final HonestStatus status in HonestStatus.values)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: VoxiSpacing.xs),
            child: Row(
              children: <Widget>[
                SizedBox(width: 110, child: StatusChip(status: status)),
                const SizedBox(width: VoxiSpacing.s),
                Expanded(
                  child: Text(
                    status.meaning,
                    style: TextStyle(
                      fontFamily: 'Roboto',
                      fontSize: VoxiType.body,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
