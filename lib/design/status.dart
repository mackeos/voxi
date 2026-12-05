import 'package:flutter/material.dart';

import 'tokens.dart';

/// The brief's honesty taxonomy, encoded so no feature can ship without an
/// explicit status label: *implemented and tested*, *partially implemented*,
/// *mocked*, *placeholder*. Release notes and screens use the same words.
enum HonestStatus { implementedAndTested, partiallyImplemented, mocked, placeholder }

extension HonestStatusLabel on HonestStatus {
  String get label => switch (this) {
        HonestStatus.implementedAndTested => 'implemented and tested',
        HonestStatus.partiallyImplemented => 'partially implemented',
        HonestStatus.mocked => 'mocked',
        HonestStatus.placeholder => 'placeholder',
      };
}

/// Small uppercase chip carrying the honest status of a feature or screen.
class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.status});

  final HonestStatus status;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: VoxiSpacing.s,
        vertical: 2,
      ),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(VoxiRadii.s),
      ),
      child: Text(
        status.label.toUpperCase(),
        style: TextStyle(
          fontSize: VoxiType.caption,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.5,
          color: scheme.onSecondaryContainer,
        ),
      ),
    );
  }
}
