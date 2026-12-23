import 'package:flutter/material.dart';

/// Comprehensive utility class for color operations in the app
class ColorUtility {
  // Default app color - ONLY used when database has no color setting
  static const Color defaultColor = Color(0xFF864AF9); // Default purple
  static const String defaultColorHex = '#FF864AF9';

  // "Safe black" is a very dark grey that looks like black but avoids Android UI issues
  static const Color safeBlack = Color(0xFF010101);
  static const String safeBlackHex = '#FF010101';

  /// Convert a hex string to Color - CRITICAL METHOD THAT MUST WORK CORRECTLY
  static Color hexToColor(String hexString) {
    String hex = hexString.replaceAll('#', '');
    if (hex.length == 6) {
      hex = 'FF$hex'; // Add alpha if missing
    }
    return Color(int.parse(hex, radix: 16));
  }

  /// Convert a Color to RGB string format
  static String colorToRgbString(Color color) {
    final int r = color.r.round();
    final int g = color.g.round();
    final int b = color.b.round();
    return 'RGB: $r, $g, $b';
  }

  /// Convert a Color to hex string with proper formatting
  static String colorToHex(Color color) {
    return '#${color.toARGB32().toRadixString(16).padLeft(8, '0').substring(2)}';
  }

  /// Convert Color to hex string (with alpha)
  static String colorToHexString(Color color) {
    return '#${color.toARGB32().toRadixString(16).padLeft(8, '0')}';
  }

  /// Create a Color from RGB components
  static Color fromRGB(int r, int g, int b) {
    return Color.fromRGBO(r, g, b, 1.0);
  }

  /// Compare two colors by their components
  static bool colorsEqual(Color a, Color b) {
    return a.r == b.r && a.g == b.g && a.b == b.b && a.a == b.a;
  }

  /// Get contrasting text color (black or white) based on background color.
  ///
  /// White is preferred until it stops being readable, which is how most
  /// people expect coloured buttons to look.
  static Color getContrastingColor(Color backgroundColor) =>
      _contrast(backgroundColor, Colors.white) >= 3
          ? Colors.white
          : Colors.black;

  static double _contrast(Color a, Color b) {
    final la = a.computeLuminance() + 0.05;
    final lb = b.computeLuminance() + 0.05;
    return la > lb ? la / lb : lb / la;
  }

  /// The closest shade of [color] that stands out from [background] by at
  /// least [ratio] (WCAG contrast), keeping its hue.
  static Color readableOn(Color color, Color background, double ratio) {
    final step = background.computeLuminance() > 0.18 ? -0.02 : 0.02;
    var hsl = HSLColor.fromColor(color);
    while (_contrast(hsl.toColor(), background) < ratio &&
        (step < 0 ? hsl.lightness > 0 : hsl.lightness < 1)) {
      hsl = hsl.withLightness((hsl.lightness + step).clamp(0.0, 1.0));
    }
    return hsl.toColor();
  }

  /// How to fill a large area with [color]: the background, as close to the
  /// real colour as possible, and the text colour that is readable on it.
  ///
  /// With [dim] very light colours are toned down, so they do not dazzle next
  /// to a dark page.
  static ({Color background, Color ink}) panel(Color color,
      {bool dim = false}) {
    if (dim) {
      var hsl = HSLColor.fromColor(color);
      while (hsl.toColor().computeLuminance() > 0.45) {
        hsl = hsl.withLightness(hsl.lightness - 0.01);
      }
      color = hsl.toColor();
    }
    const dark = Color(0xFF17171A);
    if (_contrast(color, Colors.white) >= 4.5) {
      return (background: color, ink: Colors.white);
    }
    // A light colour turned dark is a different colour: yellow becomes olive.
    if (_contrast(color, dark) >= 6) return (background: color, ink: dark);
    return (
      background: readableOn(color, Colors.white, 4.5),
      ink: Colors.white,
    );
  }

  /// Lightens a color by the given percent
  static Color lighten(Color color, double percent) {
    assert(percent >= 0 && percent <= 1);
    return Color.fromRGBO(
      (color.r + ((255 - color.r) * percent)).round().clamp(0, 255),
      (color.g + ((255 - color.g) * percent)).round().clamp(0, 255),
      (color.b + ((255 - color.b) * percent)).round().clamp(0, 255),
      1.0,
    );
  }

  /// Darkens a color by the given percent
  static Color darken(Color color, double percent) {
    assert(percent >= 0 && percent <= 1);

    return Color.fromRGBO(
      (color.r * (1 - percent)).round().clamp(0, 255),
      (color.g * (1 - percent)).round().clamp(0, 255),
      (color.b * (1 - percent)).round().clamp(0, 255),
      1.0,
    );
  }
}
