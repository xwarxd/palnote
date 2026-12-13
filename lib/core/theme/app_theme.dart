import 'package:flutter/material.dart';

import 'palette.dart';

/// PalNote's look: cool white surfaces, deep ink text, and the user's
/// accent (light blue by default) for anything that can be acted on.
abstract final class AppTheme {
  static const String font = 'PlusJakartaSans';

  static ThemeData light(Color accent) => _build(accent, Brightness.light);
  static ThemeData dark(Color accent) => _build(accent, Brightness.dark);

  static ThemeData _build(Color accent, Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final base = ColorScheme.fromSeed(seedColor: accent, brightness: brightness);
    final primary = isDark ? Color.lerp(accent, Colors.white, 0.18)! : accent;
    final scheme = base.copyWith(
      primary: primary,
      onPrimary: Colors.white,
      primaryContainer: isDark
          ? Color.lerp(accent, const Color(0xFF0B1118), 0.72)
          : Color.lerp(accent, Colors.white, 0.86),
      onPrimaryContainer: isDark
          ? Color.lerp(accent, Colors.white, 0.55)
          : Color.lerp(accent, const Color(0xFF07111F), 0.55),
      surface: isDark ? const Color(0xFF121A24) : Colors.white,
      onSurface: isDark ? const Color(0xFFE9EEF5) : Palette.ink,
      onSurfaceVariant: isDark ? const Color(0xFF8D9AAD) : const Color(0xFF66748A),
      surfaceContainerLowest: isDark ? const Color(0xFF0B1118) : Colors.white,
      surfaceContainerLow: isDark ? const Color(0xFF0E151E) : const Color(0xFFF4F7FB),
      surfaceContainer: isDark ? const Color(0xFF18212D) : const Color(0xFFEEF2F8),
      surfaceContainerHigh: isDark ? const Color(0xFF1E2835) : const Color(0xFFE6ECF4),
      surfaceContainerHighest: isDark ? const Color(0xFF253141) : const Color(0xFFDDE5EF),
      outline: isDark ? const Color(0xFF3A4757) : const Color(0xFFC9D3E0),
      outlineVariant: isDark ? const Color(0xFF233040) : const Color(0xFFE4E9F1),
      inverseSurface: isDark ? const Color(0xFFE9EEF5) : Palette.ink,
      onInverseSurface: isDark ? Palette.ink : Colors.white,
    );

    final text = _textTheme(scheme);
    final radius = BorderRadius.circular(20);

    return ThemeData(
      useMaterial3: true,
      fontFamily: font,
      colorScheme: scheme,
      brightness: brightness,
      textTheme: text,
      scaffoldBackgroundColor: scheme.surfaceContainerLow,
      splashFactory: InkSparkle.splashFactory,
      visualDensity: VisualDensity.standard,
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surfaceContainerLow,
        foregroundColor: scheme.onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleSpacing: 20,
        titleTextStyle: text.titleLarge?.copyWith(fontSize: 20, fontWeight: FontWeight.w800),
      ),
      cardTheme: CardThemeData(
        color: scheme.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: isDark ? BorderSide(color: scheme.outlineVariant) : BorderSide.none,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: scheme.primaryContainer,
        indicatorShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        elevation: 0,
        height: 66,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontFamily: font,
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: states.contains(WidgetState.selected)
                ? scheme.onSurface
                : scheme.onSurfaceVariant,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            size: 24,
            color: states.contains(WidgetState.selected)
                ? scheme.onPrimaryContainer
                : scheme.onSurfaceVariant,
          ),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: scheme.primary,
        foregroundColor: Colors.white,
        elevation: 3,
        focusElevation: 3,
        hoverElevation: 4,
        highlightElevation: 4,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        extendedTextStyle: const TextStyle(
          fontFamily: font,
          fontWeight: FontWeight.w700,
          fontSize: 15,
        ),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: scheme.surfaceContainer,
        hintStyle: TextStyle(color: scheme.onSurfaceVariant, fontWeight: FontWeight.w500),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: scheme.primary, width: 1.6),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 50),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          textStyle: const TextStyle(fontFamily: font, fontWeight: FontWeight.w700, fontSize: 15),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 50),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          foregroundColor: scheme.onSurface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          side: BorderSide(color: scheme.outlineVariant, width: 1.4),
          textStyle: const TextStyle(fontFamily: font, fontWeight: FontWeight.w700, fontSize: 15),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          textStyle: const TextStyle(fontFamily: font, fontWeight: FontWeight.w700, fontSize: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(foregroundColor: scheme.onSurface),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          backgroundColor: scheme.surfaceContainer,
          selectedBackgroundColor: scheme.surface,
          selectedForegroundColor: scheme.onSurface,
          foregroundColor: scheme.onSurfaceVariant,
          side: BorderSide(color: scheme.surfaceContainer, width: 3),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(fontFamily: font, fontWeight: FontWeight.w700, fontSize: 13),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        side: BorderSide.none,
        backgroundColor: scheme.surfaceContainer,
        selectedColor: scheme.primaryContainer,
        checkmarkColor: scheme.onPrimaryContainer,
        labelStyle: TextStyle(
          fontFamily: font,
          color: scheme.onSurface,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      ),
      checkboxTheme: CheckboxThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        side: BorderSide(color: scheme.outline, width: 1.6),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: scheme.outline,
        dragHandleSize: const Size(36, 4),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        titleTextStyle: text.titleLarge,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: scheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 6,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: text.bodyLarge,
      ),
      listTileTheme: ListTileThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        titleTextStyle: text.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
        subtitleTextStyle: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
        iconColor: scheme.onSurfaceVariant,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: TextStyle(
          fontFamily: font,
          color: scheme.onInverseSurface,
          fontWeight: FontWeight.w600,
        ),
        actionTextColor: isDark ? accent : Palette.skyLight,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      dividerTheme: DividerThemeData(color: scheme.outlineVariant, space: 1, thickness: 1),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? Colors.white : scheme.outline,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? scheme.primary : scheme.surfaceContainerHigh,
        ),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: scheme.primary,
        linearTrackColor: scheme.surfaceContainerHigh,
      ),
    );
  }

  static TextTheme _textTheme(ColorScheme scheme) {
    TextStyle s(double size, FontWeight w, {double ls = 0, double? h, Color? c}) => TextStyle(
      fontFamily: font,
      fontSize: size,
      fontWeight: w,
      letterSpacing: ls,
      height: h,
      color: c ?? scheme.onSurface,
    );
    final muted = scheme.onSurfaceVariant;
    return TextTheme(
      displayLarge: s(56, FontWeight.w800, ls: -2, h: 1.05),
      displayMedium: s(44, FontWeight.w800, ls: -1.6, h: 1.05),
      displaySmall: s(34, FontWeight.w800, ls: -1.2, h: 1.1),
      headlineLarge: s(30, FontWeight.w800, ls: -1, h: 1.15),
      headlineMedium: s(26, FontWeight.w800, ls: -0.8, h: 1.15),
      headlineSmall: s(22, FontWeight.w800, ls: -0.5, h: 1.2),
      titleLarge: s(18, FontWeight.w700, ls: -0.3, h: 1.25),
      titleMedium: s(16, FontWeight.w700, ls: -0.2, h: 1.3),
      titleSmall: s(14, FontWeight.w700, h: 1.3),
      bodyLarge: s(16, FontWeight.w500, h: 1.45),
      bodyMedium: s(14, FontWeight.w500, h: 1.45),
      bodySmall: s(12.5, FontWeight.w500, h: 1.4, c: muted),
      labelLarge: s(14, FontWeight.w700),
      labelMedium: s(12.5, FontWeight.w700),
      labelSmall: s(11.5, FontWeight.w700, ls: 0.1),
    );
  }

  /// Soft, layered shadow for raised cards in light mode. Dark mode relies
  /// on a hairline border instead.
  static List<BoxShadow> cardShadow(ColorScheme scheme) {
    if (scheme.brightness == Brightness.dark) return const [];
    return const [
      BoxShadow(color: Color(0x0A0F1B2D), blurRadius: 2, offset: Offset(0, 1)),
      BoxShadow(color: Color(0x0F0F1B2D), blurRadius: 18, offset: Offset(0, 6)),
    ];
  }

  /// The gradient used on hero surfaces (the Now card, focus timer).
  static LinearGradient heroGradient(ColorScheme scheme) {
    final isDark = scheme.brightness == Brightness.dark;
    final p = scheme.primary;
    return LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: isDark
          ? [Color.lerp(p, const Color(0xFF0B1118), 0.45)!, Color.lerp(p, const Color(0xFF0B1118), 0.7)!]
          : [Color.lerp(p, Colors.white, 0.12)!, Color.lerp(p, const Color(0xFF0B3A6B), 0.18)!],
    );
  }

  static Color priorityColor(int priority) => switch (priority) {
    2 => Palette.priorityHigh,
    1 => Palette.priorityMedium,
    _ => Palette.priorityLow,
  };
}
