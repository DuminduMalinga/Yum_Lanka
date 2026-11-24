import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';

/// Poppins for headings, Inter for body text.
abstract final class AppText {
  static TextStyle heading(
    double size, {
    FontWeight weight = FontWeight.w700,
    Color? color,
    double? letterSpacing,
    double? height,
  }) => GoogleFonts.poppins(fontSize: size, fontWeight: weight, color: color, letterSpacing: letterSpacing, height: height);

  static TextStyle body(
    double size, {
    FontWeight weight = FontWeight.w400,
    Color? color,
    double? height,
    double? letterSpacing,
  }) => GoogleFonts.inter(fontSize: size, fontWeight: weight, color: color, height: height, letterSpacing: letterSpacing);
}

abstract final class AppTheme {
  static ThemeData dark = _build(Brightness.dark, YLColors.dark);
  static ThemeData light = _build(Brightness.light, YLColors.light);

  static ThemeData _build(Brightness brightness, YLColors c) {
    final base = ThemeData(useMaterial3: true, brightness: brightness);
    final textTheme = GoogleFonts.interTextTheme(base.textTheme)
        .apply(bodyColor: c.text, displayColor: c.text)
        .copyWith(
          headlineLarge: GoogleFonts.poppins(fontWeight: FontWeight.w700, color: c.text),
          headlineMedium: GoogleFonts.poppins(fontWeight: FontWeight.w700, color: c.text),
          titleLarge: GoogleFonts.poppins(fontWeight: FontWeight.w600, color: c.text),
        );
    return base.copyWith(
      scaffoldBackgroundColor: c.background,
      canvasColor: c.background,
      colorScheme: (brightness == Brightness.dark ? const ColorScheme.dark() : const ColorScheme.light()).copyWith(
        primary: Brand.orange,
        onPrimary: Brand.onOrange,
        secondary: c.accent,
        surface: c.surface,
        onSurface: c.text,
        error: Brand.danger,
      ),
      textTheme: textTheme,
      extensions: [c],
      splashFactory: InkSparkle.splashFactory,
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: Brand.orange,
        selectionColor: Brand.orange.withValues(alpha: .35),
        selectionHandleColor: Brand.orange,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: c.surfaceRaised,
        contentTextStyle: AppText.body(14, weight: FontWeight.w500, color: c.text),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      bottomSheetTheme: BottomSheetThemeData(backgroundColor: c.sheet, surfaceTintColor: Colors.transparent),
      dialogTheme: DialogThemeData(backgroundColor: c.surfaceAlt, surfaceTintColor: Colors.transparent),
    );
  }
}
