import 'package:flutter/material.dart';

/// Stitch Restaurant Operations Management Suite design tokens (Cobalt #0037B0 + Slate).
class StitchColors {
  static const Color background = Color(0xFFF8FAFC);
  static const Color surfaceWhite = Color(0xFFFFFFFF);
  static const Color surfaceLow = Color(0xFFF1F5F9);
  static const Color surfaceMid = Color(0xFFE2E8F0);
  static const Color surfaceHigh = Color(0xFFCBD5E1);

  static const Color textDark = Color(0xFF1A1B23);
  static const Color textMuted = Color(0xFF434655);

  static const Color primary = Color(0xFF0037B0);
  static const Color primaryDark = Color(0xFF002682);
  static const Color primaryBright = Color(0xFF1D4ED8);
  static const Color primaryContainer = Color(0xFFDCE1FF);
  static const Color primarySoftBg = Color(0xFFEEF2FF);

  static const Color success = Color(0xFF15803D);
  static const Color successBg = Color(0xFFDCFCE7);
  static const Color successText = Color(0xFF14532D);

  static const Color warning = Color(0xFFB45309);
  static const Color warningBg = Color(0xFFFEF3C7);
  static const Color warningText = Color(0xFF78350F);

  static const Color error = Color(0xFFBA1A1A);
  static const Color errorBg = Color(0xFFFFDAD6);
  static const Color errorText = Color(0xFF93000A);

  static const Color info = Color(0xFF0037B0);
  static const Color infoBg = Color(0xFFDCE1FF);

  static const Color outline = Color(0xFF64748B);
  static const Color outlineVariant = Color(0xFFCBD5E1);
  static const Color borderSubtle = Color(0xFFE2E8F0);
}

ThemeData buildStitchLightTheme() {
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    scaffoldBackgroundColor: StitchColors.background,
    primaryColor: StitchColors.primary,
    colorScheme: const ColorScheme.light(
      primary: StitchColors.primary,
      onPrimary: Colors.white,
      primaryContainer: StitchColors.primaryContainer,
      onPrimaryContainer: StitchColors.primaryDark,
      secondary: StitchColors.textMuted,
      onSecondary: Colors.white,
      secondaryContainer: StitchColors.surfaceMid,
      onSecondaryContainer: Color(0xFF1E293B),
      tertiary: StitchColors.warning,
      onTertiary: Colors.white,
      tertiaryContainer: StitchColors.warningBg,
      error: StitchColors.error,
      onError: Colors.white,
      errorContainer: StitchColors.errorBg,
      onErrorContainer: StitchColors.errorText,
      surface: StitchColors.surfaceWhite,
      onSurface: StitchColors.textDark,
      onSurfaceVariant: StitchColors.textMuted,
      surfaceContainerLowest: StitchColors.surfaceWhite,
      surfaceContainerLow: StitchColors.surfaceLow,
      surfaceContainer: StitchColors.surfaceMid,
      surfaceContainerHigh: StitchColors.surfaceHigh,
      surfaceContainerHighest: StitchColors.surfaceHigh,
      outline: StitchColors.outline,
      outlineVariant: StitchColors.outlineVariant,
    ),
    cardTheme: CardThemeData(
      color: StitchColors.surfaceWhite,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: StitchColors.outlineVariant, width: 1),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: StitchColors.surfaceWhite,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: StitchColors.outlineVariant, width: 1),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: StitchColors.primary,
        foregroundColor: Colors.white,
        elevation: 0,
        minimumSize: const Size(0, 42),
        textStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: StitchColors.textDark,
        backgroundColor: StitchColors.surfaceWhite,
        minimumSize: const Size(0, 42),
        side: const BorderSide(color: StitchColors.outlineVariant, width: 1),
        textStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(0, 40)),
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return StitchColors.primary;
          return StitchColors.surfaceWhite;
        }),
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return Colors.white;
          return StitchColors.textDark;
        }),
        side: const WidgetStatePropertyAll(
          BorderSide(color: StitchColors.outlineVariant, width: 1),
        ),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: StitchColors.surfaceWhite,
      selectedColor: StitchColors.primary,
      secondarySelectedColor: StitchColors.primary,
      checkmarkColor: Colors.white,
      color: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return StitchColors.primary;
        return StitchColors.surfaceWhite;
      }),
      labelStyle: WidgetStateTextStyle.resolveWith((states) {
        return TextStyle(
          color: states.contains(WidgetState.selected)
              ? Colors.white
              : StitchColors.textDark,
          fontWeight: FontWeight.w600,
          fontSize: 13,
        );
      }),
      secondaryLabelStyle: const TextStyle(
        color: Colors.white,
        fontWeight: FontWeight.w600,
        fontSize: 13,
      ),
      side: const BorderSide(color: StitchColors.outlineVariant, width: 1),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: StitchColors.background,
      labelStyle: const TextStyle(color: StitchColors.textMuted),
      hintStyle: const TextStyle(color: StitchColors.outline),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: StitchColors.outlineVariant, width: 1),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: StitchColors.primary, width: 1.5),
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: StitchColors.outlineVariant, width: 1),
      ),
    ),
    dividerColor: StitchColors.outlineVariant,
  );
}
