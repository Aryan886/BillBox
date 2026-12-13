import 'package:flutter/material.dart';

/// BillBox's look: black ink on a warm near-white page, white cards with a
/// soft two-layer shadow, pure black for the main action. No accent colour.
///
/// Values come from the design spec (design tokens). Screens should use these
/// names, or the theme, instead of writing colours and sizes inline.
abstract final class AppColors {
  /// Main actions (buttons, FAB). Pure black, not softened.
  static const primary = Color(0xFF000000);
  static const onPrimary = Color(0xFFFFFFFF);

  /// Headings and important text.
  static const ink = Color(0xFF242424);

  /// Secondary text.
  static const body = Color(0xFF555555);

  /// Least important text: hints, disabled.
  static const mute = Color(0xFF888888);

  /// 1px borders and dividers.
  static const hairline = Color(0xFFE5E5E5);

  /// Cards, sheets and inputs.
  static const canvas = Color(0xFFFFFFFF);

  /// The page background.
  static const canvasSoft = Color(0xFFF4F4F4);

  static const error = Color(0xFFEF4444);
}

abstract final class AppRadius {
  /// Buttons, inputs, chips. Kept separate from [card] on purpose.
  static const button = 8.0;

  /// Cards and sheets.
  static const card = 16.0;

  /// Fully round ends: badges only, never buttons.
  static const full = 9999.0;
}

/// Spacing scale, on a 4px base. Names match the design spec's tokens
/// (s2xl is the spec's 2xl); only the steps the app uses are listed.
abstract final class AppSpacing {
  static const xxs = 4.0;
  static const xs = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const s2xl = 24.0;
  static const s5xl = 48.0;
}

/// The card shadow: a tight dark contact edge plus a faint wide glow.
/// Never a single heavy drop shadow.
const cardShadow = [
  BoxShadow(
    color: Color.fromRGBO(36, 36, 36, 0.7),
    offset: Offset(0, 1),
    blurRadius: 5,
    spreadRadius: -4,
  ),
  BoxShadow(
    color: Color.fromRGBO(36, 36, 36, 0.05),
    offset: Offset(0, 4),
    blurRadius: 8,
  ),
];

/// Cal Sans is the display face: headings of 18px and up only, never in
/// buttons or small labels. It is a variable font: the weight is set on its
/// 'wght' axis (pubspec declares the file as weight 600, so Flutter doesn't
/// also fake-bold it), and 'opsz' picks the design drawn for that size.
TextStyle _display(double size, double height, {double letterSpacing = 0}) {
  return TextStyle(
    fontFamily: 'Cal Sans',
    fontSize: size,
    height: height / size,
    fontWeight: FontWeight.w600,
    fontVariations: [
      const FontVariation.weight(600),
      FontVariation.opticalSize(size),
    ],
    letterSpacing: letterSpacing,
    color: AppColors.ink,
  );
}

/// Everything else uses the system font at weight 400 or 500 only.
TextStyle _text(double size, double height, FontWeight weight, Color color) {
  return TextStyle(
    fontSize: size,
    height: height / size,
    fontWeight: weight,
    color: color,
  );
}

ThemeData buildAppTheme() {
  final textTheme = TextTheme(
    displayMedium: _display(32, 38), // screen headlines
    titleLarge: _display(18, 23.4, letterSpacing: -0.2), // card headlines
    titleMedium: _text(16, 24, FontWeight.w500, AppColors.ink),
    bodyLarge: _text(16, 24, FontWeight.w400, AppColors.ink),
    bodyMedium: _text(14, 20, FontWeight.w400, AppColors.body),
    bodySmall: _text(12, 16, FontWeight.w400, AppColors.body),
    labelLarge: _text(14, 20, FontWeight.w500, AppColors.ink), // buttons
  );

  const buttonShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(AppRadius.button)),
  );
  const buttonPadding = EdgeInsets.symmetric(
    horizontal: AppSpacing.s2xl,
    vertical: AppSpacing.md,
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: const ColorScheme.light(
      primary: AppColors.primary,
      onPrimary: AppColors.onPrimary,
      secondary: AppColors.ink,
      onSecondary: AppColors.onPrimary,
      surface: AppColors.canvas,
      onSurface: AppColors.ink,
      onSurfaceVariant: AppColors.body,
      outline: AppColors.hairline,
      outlineVariant: AppColors.hairline,
      error: AppColors.error,
      onError: AppColors.onPrimary,
    ),
    scaffoldBackgroundColor: AppColors.canvasSoft,
    textTheme: textTheme,
    dividerColor: AppColors.hairline,
    appBarTheme: AppBarTheme(
      backgroundColor: AppColors.canvasSoft,
      foregroundColor: AppColors.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: textTheme.displayMedium,
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: AppColors.primary,
      foregroundColor: AppColors.onPrimary,
      elevation: 2,
      shape: buttonShape,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.primary,
        foregroundColor: AppColors.onPrimary,
        shape: buttonShape,
        padding: buttonPadding,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.ink,
        shape: buttonShape,
        padding: buttonPadding,
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: AppColors.canvas,
      showDragHandle: true,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadius.card),
        ),
      ),
    ),
    dialogTheme: const DialogThemeData(
      backgroundColor: AppColors.canvas,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(AppRadius.card)),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.canvas,
      contentTextStyle: textTheme.bodyMedium?.copyWith(color: AppColors.ink),
      actionTextColor: AppColors.primary,
      elevation: 2,
      shape: buttonShape,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.canvas,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xs,
      ),
      border: _inputBorder(AppColors.hairline),
      enabledBorder: _inputBorder(AppColors.hairline),
      focusedBorder: _inputBorder(AppColors.ink),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: AppColors.ink,
    ),
  );
}

OutlineInputBorder _inputBorder(Color color) => OutlineInputBorder(
  borderRadius: const BorderRadius.all(Radius.circular(AppRadius.button)),
  borderSide: BorderSide(color: color),
);
