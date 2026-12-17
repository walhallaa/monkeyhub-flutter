import 'package:flutter/material.dart';

import 'app_theme.dart';

/// The "hush" colour of whispers, derived from the theme.
///
/// Same recipe as [VanishPalette]: no theme owns a hush colour, so the
/// accent's hue is rotated to a quiet teal while its saturation and
/// lightness are kept in a band that reads on any surface. Teal, not violet:
/// vanish mode already owns violet, and a whisper inside a vanishing chat
/// must still stand apart from it.
///
/// ONE helper for everything whisper-coloured (rail, glyph, header ink,
/// bubble wash, field plate, send disc), so they can never drift.
class WhisperPalette {
  WhisperPalette(this.theme)
      : hush = hushOf(theme.accent),
        dark = ThemeData.estimateBrightnessForColor(theme.background) ==
            Brightness.dark;

  final AppTheme theme;

  /// The hush colour itself: rail, glyph, send disc, picker ticks.
  final Color hush;
  final bool dark;

  static Color hushOf(Color accent) {
    final hsl = HSLColor.fromColor(accent);
    return HSLColor.fromAHSL(
      1,
      188,
      hsl.saturation.clamp(0.4, 0.75).toDouble(),
      hsl.lightness.clamp(0.46, 0.62).toDouble(),
    ).toColor();
  }

  /// Text and glyph ink in the hush family, readable on a bubble or the
  /// page: lighter on dark surfaces, deeper on light ones.
  Color get ink {
    final hsl = HSLColor.fromColor(hush);
    return hsl
        .withLightness((dark ? hsl.lightness + 0.14 : hsl.lightness - 0.2)
            .clamp(0.2, 0.8)
            .toDouble())
        .toColor();
  }

  /// A readable glyph colour on top of [hush] (the send disc).
  Color get onHush => ThemeData.estimateBrightnessForColor(hush) ==
          Brightness.dark
      ? const Color(0xFFFFFFFF)
      : const Color(0xFF000000);

  /// The wash of a received whisper bubble and of the field plate in
  /// whisper mode: [hush] at a whisper, stronger on light themes.
  Color get wash => hush.withValues(alpha: dark ? 0.18 : 0.14);

  /// A fainter wash, for the composer lane and the picker's summary.
  Color get softWash => hush.withValues(alpha: dark ? 0.10 : 0.08);

  /// The hairline round a whisper bubble, the field plate and the preview.
  Color get hairline => hush.withValues(alpha: dark ? 0.55 : 0.50);

  /// The fill of YOUR whisper bubble: your bubble colour [base] deepened
  /// toward the hush colour, so it still reads as yours.
  Color mine(Color base) => Color.lerp(base, hush, 0.45)!;
}

extension WhisperTheme on AppTheme {
  /// The whisper colours of this theme (`theme.whisper.hush`, `.wash` …).
  /// Cheap: a handful of HSL conversions, only built where a whisper is.
  WhisperPalette get whisper => WhisperPalette(this);

  /// The tint of a whisper bubble or plate.
  Color get whisperTint => whisper.wash;
}
