import 'package:material_ui/material_ui.dart';

/// Brand colors that do not change between light and dark mode.
abstract final class Brand {
  static const orange = Color(0xFFFF7A1A);
  static const orangeHover = Color(0xFFFF8A3D);
  static const orangeLight = Color(0xFFFF9A52);
  static const peach = Color(0xFFFFB27A);
  static const onOrange = Color(0xFF140A04);
  static const gradientTop = Color(0xFFFF8A2B);
  static const gradientBottom = Color(0xFFF7700F);
  static const success = Color(0xFF5BE3A0);
  static const danger = Color(0xFFE5484D);
  static const dangerText = Color(0xFFFF8A8E);
  static const heart = Color(0xFFFF5A5F);
  static const star = Color(0xFFFFB020);
  static const confettiYellow = Color(0xFFFFC34D);

  static const buttonGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [gradientTop, gradientBottom],
  );
}

/// Surface and text colors that change with the theme.
@immutable
class YLColors extends ThemeExtension<YLColors> {
  const YLColors({
    required this.background,
    required this.surface,
    required this.surfaceAlt,
    required this.surfaceRaised,
    required this.sheet,
    required this.control,
    required this.text,
    required this.textSecondary,
    required this.textMuted,
    required this.border,
    required this.borderStrong,
    required this.dotInactive,
    required this.trackOff,
    required this.knobOff,
    required this.navBar,
    required this.dishBackdrop,
    required this.accent,
  });

  final Color background;
  final Color surface;
  final Color surfaceAlt;
  final Color surfaceRaised;
  final Color sheet;
  final Color control;
  final Color text;
  final Color textSecondary;
  final Color textMuted;
  final Color border;
  final Color borderStrong;
  final Color dotInactive;
  final Color trackOff;
  final Color knobOff;
  final Color navBar;

  /// Radial backdrop behind cut-out dish images.
  final Gradient dishBackdrop;

  /// Orange for text and icons that passes contrast on this theme's surfaces.
  final Color accent;

  static const dark = YLColors(
    background: Color(0xFF0E0B0A),
    surface: Color(0xFF1A1513),
    surfaceAlt: Color(0xFF1E1916),
    surfaceRaised: Color(0xFF241D1A),
    sheet: Color(0xFF15110F),
    control: Color(0xFF322925),
    text: Color(0xFFF6EFE9),
    textSecondary: Color(0xFFB8ADA5),
    textMuted: Color(0xFF8E837B),
    border: Color(0x14FFFFFF),
    borderStrong: Color(0x24FFFFFF),
    dotInactive: Color(0xFF4A403A),
    trackOff: Color(0xFF3A322C),
    knobOff: Color(0xFF8E837B),
    navBar: Color(0xF01E1815),
    dishBackdrop: RadialGradient(center: Alignment(0, 0.2), radius: 0.7, colors: [Color(0xFF3A2414), Color(0xFF211A16)]),
    accent: Color(0xFFFF8A3D),
  );

  static const light = YLColors(
    background: Color(0xFFF8F3EF),
    surface: Color(0xFFFFFFFF),
    surfaceAlt: Color(0xFFF3ECE6),
    surfaceRaised: Color(0xFFEFE6DF),
    sheet: Color(0xFFFFFFFF),
    control: Color(0xFFE6DCD4),
    text: Color(0xFF1E1713),
    textSecondary: Color(0xFF62564E),
    textMuted: Color(0xFF7A6E66),
    border: Color(0x14000000),
    borderStrong: Color(0x26000000),
    dotInactive: Color(0xFFD9CFC7),
    trackOff: Color(0xFFD9CFC7),
    knobOff: Color(0xFFFFFFFF),
    navBar: Color(0xF5FFFFFF),
    dishBackdrop: RadialGradient(center: Alignment(0, 0.2), radius: 0.7, colors: [Color(0xFFFFE2CC), Color(0xFFF6EDE6)]),
    accent: Color(0xFFB84D05),
  );

  @override
  YLColors copyWith() => this;

  @override
  YLColors lerp(covariant YLColors? other, double t) {
    if (other == null) return this;
    return YLColors(
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceAlt: Color.lerp(surfaceAlt, other.surfaceAlt, t)!,
      surfaceRaised: Color.lerp(surfaceRaised, other.surfaceRaised, t)!,
      sheet: Color.lerp(sheet, other.sheet, t)!,
      control: Color.lerp(control, other.control, t)!,
      text: Color.lerp(text, other.text, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      border: Color.lerp(border, other.border, t)!,
      borderStrong: Color.lerp(borderStrong, other.borderStrong, t)!,
      dotInactive: Color.lerp(dotInactive, other.dotInactive, t)!,
      trackOff: Color.lerp(trackOff, other.trackOff, t)!,
      knobOff: Color.lerp(knobOff, other.knobOff, t)!,
      navBar: Color.lerp(navBar, other.navBar, t)!,
      dishBackdrop: Gradient.lerp(dishBackdrop, other.dishBackdrop, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
    );
  }
}

extension YLColorsX on BuildContext {
  YLColors get c => Theme.of(this).extension<YLColors>()!;
}
