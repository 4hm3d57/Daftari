import 'package:flutter/material.dart';

class AppTheme {
  /// Selectable accent colors (seed colors for the M3 color scheme).
  /// Index 0 is the original violet.
  static const accentColors = <Color>[
    Color(0xFF6750A4), // violet
    Color(0xFF0B57D0), // blue
    Color(0xFF00696B), // teal
    Color(0xFF2E7D32), // green
    Color(0xFFBF5700), // orange
    Color(0xFFBA1A1A), // red
    Color(0xFF8E4585), // plum
    Color(0xFF546E7A), // slate
  ];

  static Color accent(int index) =>
      accentColors[index.clamp(0, accentColors.length - 1)];

  static ThemeData light({int seedIndex = 0}) {
    return ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: accent(seedIndex)),
      visualDensity: VisualDensity.standard,
    );
  }

  static ThemeData dark({bool amoled = false, int seedIndex = 0}) {
    final scheme = ColorScheme.fromSeed(
      seedColor: accent(seedIndex),
      brightness: Brightness.dark,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: amoled
          ? scheme.copyWith(
              surface: Colors.black,
              surfaceContainerLowest: Colors.black,
            )
          : scheme,
      scaffoldBackgroundColor: amoled ? Colors.black : null,
      visualDensity: VisualDensity.standard,
    );
  }
}
