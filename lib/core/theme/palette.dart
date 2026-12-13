import 'package:flutter/material.dart';

/// An accent the user can pick. The default is PalNote's light blue.
class AccentOption {
  const AccentOption(this.name, this.color);
  final String name;
  final Color color;
}

abstract final class Palette {
  static const Color sky = Color(0xFF3DA0EC);
  static const Color skyLight = Color(0xFF7CC4FA);
  static const Color skyPale = Color(0xFFE8F4FE);

  /// Text colour on light surfaces: a deep navy rather than pure black.
  static const Color ink = Color(0xFF0F1B2D);

  static const List<AccentOption> accents = [
    AccentOption('Sky', sky),
    AccentOption('Ocean', Color(0xFF1E6FD9)),
    AccentOption('Teal', Color(0xFF14A3A3)),
    AccentOption('Mint', Color(0xFF2EAD6B)),
    AccentOption('Lavender', Color(0xFF7C6CF2)),
    AccentOption('Rose', Color(0xFFE0567A)),
    AccentOption('Amber', Color(0xFFE59A12)),
    AccentOption('Graphite', Color(0xFF5B6B7F)),
  ];

  /// Colours offered for categories, notes and routines.
  static const List<Color> swatches = [
    Color(0xFF3DA0EC),
    Color(0xFF7C6CF2),
    Color(0xFF2EAD6B),
    Color(0xFFE59A12),
    Color(0xFFE0567A),
    Color(0xFF14A3A3),
    Color(0xFFEF6C3A),
    Color(0xFF8D6E63),
    Color(0xFF5B6B7F),
    Color(0xFFC2185B),
  ];

  /// Soft note backgrounds (index 0 = default surface).
  static const List<Color> noteLight = [
    Color(0xFFFFFFFF),
    Color(0xFFE3F2FD),
    Color(0xFFE8F5E9),
    Color(0xFFFFF8E1),
    Color(0xFFFCE4EC),
    Color(0xFFEDE7F6),
    Color(0xFFE0F7FA),
    Color(0xFFFBE9E7),
  ];

  static const List<Color> noteDark = [
    Color(0xFF1A2430),
    Color(0xFF15324A),
    Color(0xFF1B3A27),
    Color(0xFF3D3415),
    Color(0xFF42202D),
    Color(0xFF2C2446),
    Color(0xFF123A40),
    Color(0xFF402A22),
  ];

  static Color noteColor(int index, Brightness brightness) {
    final list = brightness == Brightness.dark ? noteDark : noteLight;
    return list[index.clamp(0, list.length - 1)];
  }

  static const Color priorityHigh = Color(0xFFE5484D);
  static const Color priorityMedium = Color(0xFFF2A100);
  static const Color priorityLow = Color(0xFF3DA0EC);
}
