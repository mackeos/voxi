import 'package:flutter/material.dart';

/// voxi design tokens — the single source of visual truth for M0.
/// Premium minimal, dark-first: restrained accent, calm surfaces, balanced
/// density. Themes are built only from these values so the visual language
/// stays coherent as feature screens arrive.
abstract final class VoxiColors {
  /// Restrained blue accent used as the Material seed color.
  static const Color brandSeed = Color(0xFF5B8DEF);

  static const Color success = Color(0xFF3E9B6F);
  static const Color warning = Color(0xFFC98A2D);
  static const Color danger = Color(0xFFC4524E);
}

/// Spacing scale (logical pixels).
abstract final class VoxiSpacing {
  static const double xs = 4;
  static const double s = 8;
  static const double m = 12;
  static const double l = 16;
  static const double xl = 24;
  static const double xxl = 32;
}

/// Corner radii scale.
abstract final class VoxiRadii {
  static const double s = 6;
  static const double m = 10;
  static const double l = 14;
}

/// Type scale — sizes only; weights and heights are tuned per component.
abstract final class VoxiType {
  static const double display = 32;
  static const double title = 20;
  static const double section = 16;
  static const double body = 14;
  static const double caption = 12;
}

/// Indent width per tree depth level in the channel tree.
abstract final class VoxiTree {
  static const double indentPerLevel = 20;
}

ThemeData voxiDarkTheme() => _voxiTheme(Brightness.dark);
ThemeData voxiLightTheme() => _voxiTheme(Brightness.light);

ThemeData _voxiTheme(Brightness brightness) {
  final ColorScheme scheme = ColorScheme.fromSeed(
    seedColor: VoxiColors.brandSeed,
    brightness: brightness,
  );
  final bool dark = brightness == Brightness.dark;
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor:
        dark ? const Color(0xFF101418) : const Color(0xFFFAFAF8),
    appBarTheme: AppBarTheme(
      backgroundColor: dark ? const Color(0xFF151A20) : Colors.white,
      foregroundColor: scheme.onSurface,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    dividerTheme: DividerThemeData(
      color: scheme.outlineVariant.withAlpha(77),
      thickness: 1,
      space: 1,
    ),
  );
}
