import 'package:flutter/material.dart';

/// voxi design tokens — the single source of visual truth.
///
/// Premium minimal, dark-first: a deep blue-black canvas, calm tonal
/// surfaces, one accent for what is live and a second for labels. Themes are
/// built only from these values so the visual language stays coherent as
/// feature screens arrive.
abstract final class VoxiColors {
  /// The accent of the dark theme: a mint that marks what is live (this
  /// client, a channel with people in it, the primary action).
  static const Color live = Color(0xFF4FE0AE);

  /// The accent of the light theme: the same green, dark enough to read on
  /// white.
  static const Color liveOnLight = Color(0xFF087A5A);

  /// A cool periwinkle for labels, tags and the secondary brand accent.
  static const Color label = Color(0xFFA9B8FF);
  static const Color labelOnLight = Color(0xFF3A4A9E);

  /// The brand color of the first design, kept for illustrations.
  static const Color brandSeed = Color(0xFF5B8DEF);

  static const Color success = Color(0xFF3E9B6F);
  static const Color warning = Color(0xFFC98A2D);
  static const Color danger = Color(0xFFE5696E);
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
  static const double s = 8;
  static const double m = 12;
  static const double l = 18;
  static const double sheet = 26;

  /// A fully rounded pill.
  static const double pill = 999;
}

/// Type scale — sizes only; weights and heights are tuned per component.
abstract final class VoxiType {
  static const double display = 32;
  static const double title = 22;
  static const double section = 16;
  static const double body = 14.5;
  static const double caption = 12;
}

/// The channel tree.
abstract final class VoxiTree {
  /// Indent width per depth level.
  static const double indentPerLevel = 22;

  /// The width of the column that holds a channel's expand chevron.
  static const double chevronWidth = 28;
}

/// How long the small movements of the interface take.
abstract final class VoxiMotion {
  static const Duration quick = Duration(milliseconds: 160);
}

ThemeData voxiDarkTheme() => _voxiTheme(Brightness.dark);
ThemeData voxiLightTheme() => _voxiTheme(Brightness.light);

ThemeData _voxiTheme(Brightness brightness) {
  final bool dark = brightness == Brightness.dark;
  final ColorScheme scheme = dark
      ? const ColorScheme(
          brightness: Brightness.dark,
          primary: VoxiColors.live,
          onPrimary: Color(0xFF00382A),
          primaryContainer: Color(0xFF12453A),
          onPrimaryContainer: Color(0xFFBDF6E1),
          secondary: VoxiColors.label,
          onSecondary: Color(0xFF15205A),
          secondaryContainer: Color(0xFF26305C),
          onSecondaryContainer: Color(0xFFDEE4FF),
          tertiary: Color(0xFFF3BC6A),
          onTertiary: Color(0xFF422C00),
          tertiaryContainer: Color(0xFF4B3B16),
          onTertiaryContainer: Color(0xFFFFE0AE),
          error: VoxiColors.danger,
          onError: Color(0xFF4A0006),
          errorContainer: Color(0xFF5C1A22),
          onErrorContainer: Color(0xFFFFDAD9),
          surface: Color(0xFF11151E),
          onSurface: Color(0xFFE8ECF4),
          onSurfaceVariant: Color(0xFF9AA5BC),
          outline: Color(0xFF35405A),
          outlineVariant: Color(0xFF222B3D),
          shadow: Colors.black,
          scrim: Colors.black,
          inverseSurface: Color(0xFFE8ECF4),
          onInverseSurface: Color(0xFF171B25),
          inversePrimary: Color(0xFF087A5A),
          surfaceTint: VoxiColors.live,
          surfaceContainerLowest: Color(0xFF0C0F16),
          surfaceContainerLow: Color(0xFF151923),
          surfaceContainer: Color(0xFF1A1F2B),
          surfaceContainerHigh: Color(0xFF212736),
          surfaceContainerHighest: Color(0xFF2A3142),
        )
      : const ColorScheme(
          brightness: Brightness.light,
          primary: VoxiColors.liveOnLight,
          onPrimary: Color(0xFFFFFFFF),
          primaryContainer: Color(0xFFB2F1D8),
          onPrimaryContainer: Color(0xFF00412F),
          secondary: VoxiColors.labelOnLight,
          onSecondary: Color(0xFFFFFFFF),
          secondaryContainer: Color(0xFFDEE3FF),
          onSecondaryContainer: Color(0xFF111D5A),
          tertiary: Color(0xFF7A5500),
          onTertiary: Color(0xFFFFFFFF),
          tertiaryContainer: Color(0xFFFFE0AE),
          onTertiaryContainer: Color(0xFF261A00),
          error: Color(0xFFB3262C),
          onError: Color(0xFFFFFFFF),
          errorContainer: Color(0xFFFFDAD9),
          onErrorContainer: Color(0xFF4A0006),
          surface: Color(0xFFFFFFFF),
          onSurface: Color(0xFF151923),
          onSurfaceVariant: Color(0xFF586277),
          outline: Color(0xFF7A8398),
          outlineVariant: Color(0xFFDCE2EE),
          shadow: Colors.black,
          scrim: Colors.black,
          inverseSurface: Color(0xFF232A38),
          onInverseSurface: Color(0xFFF3F5FA),
          inversePrimary: Color(0xFF4FE0AE),
          surfaceTint: VoxiColors.liveOnLight,
          surfaceContainerLowest: Color(0xFFFFFFFF),
          surfaceContainerLow: Color(0xFFF5F7FB),
          surfaceContainer: Color(0xFFEEF1F7),
          surfaceContainerHigh: Color(0xFFE8ECF3),
          surfaceContainerHighest: Color(0xFFE1E6EF),
        );

  final TextTheme text =
      (dark ? Typography.material2018().white : Typography.material2018().black)
          .apply(fontFamily: 'Roboto');

  TextStyle style(double size, FontWeight weight, Color color,
          {double? height, double? letterSpacing}) =>
      TextStyle(
        fontFamily: 'Roboto',
        fontSize: size,
        fontWeight: weight,
        color: color,
        height: height,
        letterSpacing: letterSpacing,
      );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    fontFamily: 'Roboto',
    textTheme: text,
    scaffoldBackgroundColor:
        dark ? const Color(0xFF0C0F16) : const Color(0xFFF3F5FA),
    splashFactory: InkSparkle.splashFactory,
    visualDensity: VisualDensity.standard,
    appBarTheme: AppBarTheme(
      backgroundColor: dark ? const Color(0xFF0C0F16) : const Color(0xFFF3F5FA),
      foregroundColor: scheme.onSurface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: style(VoxiType.title, FontWeight.w700, scheme.onSurface,
          letterSpacing: -0.4),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: dark ? const Color(0xFF11151E) : const Color(0xFFFFFFFF),
      surfaceTintColor: Colors.transparent,
      indicatorColor: scheme.primaryContainer,
      elevation: 0,
      height: 72,
      labelTextStyle: WidgetStatePropertyAll(
        style(12, FontWeight.w600, scheme.onSurfaceVariant),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (Set<WidgetState> states) => IconThemeData(
          size: 24,
          color: states.contains(WidgetState.selected)
              ? scheme.onPrimaryContainer
              : scheme.onSurfaceVariant,
        ),
      ),
    ),
    cardTheme: CardThemeData(
      color: scheme.surfaceContainerLow,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(VoxiRadii.l),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      margin: EdgeInsets.zero,
    ),
    dividerTheme: DividerThemeData(
      color: scheme.outlineVariant,
      thickness: 1,
      space: 1,
    ),
    chipTheme: ChipThemeData(
      backgroundColor: scheme.surfaceContainerHigh,
      selectedColor: scheme.primaryContainer,
      labelStyle:
          style(VoxiType.caption, FontWeight.w600, scheme.onSurfaceVariant),
      side: BorderSide.none,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(VoxiRadii.s)),
      ),
      padding:
          const EdgeInsets.symmetric(horizontal: VoxiSpacing.s, vertical: 2),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerHigh,
      contentPadding:
          const EdgeInsets.symmetric(horizontal: VoxiSpacing.l, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(VoxiRadii.m),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(VoxiRadii.m),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(VoxiRadii.m),
        borderSide: BorderSide(color: scheme.primary, width: 1.5),
      ),
      hintStyle: style(VoxiType.body, FontWeight.w400, scheme.onSurfaceVariant),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 48),
        padding: const EdgeInsets.symmetric(horizontal: VoxiSpacing.xl),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(VoxiRadii.pill)),
        ),
        textStyle: style(14.5, FontWeight.w600, scheme.onPrimary),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        minimumSize: const Size(64, 48),
        elevation: 0,
        backgroundColor: scheme.surfaceContainerHighest,
        foregroundColor: scheme.onSurface,
        padding: const EdgeInsets.symmetric(horizontal: VoxiSpacing.xl),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(VoxiRadii.pill)),
        ),
        textStyle: style(14.5, FontWeight.w600, scheme.onSurface),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 48),
        foregroundColor: scheme.primary,
        padding: const EdgeInsets.symmetric(horizontal: VoxiSpacing.xl),
        side: BorderSide(color: scheme.outline),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(VoxiRadii.pill)),
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 44),
        padding: const EdgeInsets.symmetric(horizontal: VoxiSpacing.l),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(VoxiRadii.pill)),
        ),
        textStyle: style(14.5, FontWeight.w600, scheme.primary),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: scheme.onSurfaceVariant,
        highlightColor: scheme.onSurfaceVariant.withAlpha(40),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: dark ? const Color(0xFF151923) : const Color(0xFFFFFFFF),
      surfaceTintColor: Colors.transparent,
      modalBackgroundColor:
          dark ? const Color(0xFF151923) : const Color(0xFFFFFFFF),
      showDragHandle: true,
      dragHandleColor: scheme.outline,
      shape: const RoundedRectangleBorder(
        borderRadius:
            BorderRadius.vertical(top: Radius.circular(VoxiRadii.sheet)),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: scheme.inverseSurface,
      contentTextStyle: style(14, FontWeight.w500, scheme.onInverseSurface),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(VoxiRadii.m)),
      ),
    ),
    listTileTheme: ListTileThemeData(
      iconColor: scheme.onSurfaceVariant,
      titleTextStyle:
          style(VoxiType.body + 1, FontWeight.w600, scheme.onSurface),
      subtitleTextStyle:
          style(VoxiType.caption + 1, FontWeight.w400, scheme.onSurfaceVariant),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (Set<WidgetState> states) => states.contains(WidgetState.selected)
            ? scheme.onPrimary
            : scheme.onSurfaceVariant,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (Set<WidgetState> states) => states.contains(WidgetState.selected)
            ? scheme.primary
            : scheme.surfaceContainerHighest,
      ),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: scheme.primary),
    dialogTheme: DialogThemeData(
      backgroundColor: scheme.surfaceContainerLow,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(VoxiRadii.l),
      ),
      titleTextStyle:
          style(VoxiType.section, FontWeight.w700, scheme.onSurface),
      contentTextStyle: style(
          VoxiType.body, FontWeight.w400, scheme.onSurfaceVariant,
          height: 1.5),
    ),
  );
}
