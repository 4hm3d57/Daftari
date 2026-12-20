import 'package:flutter/material.dart';

class AppTheme {
  static const seed = Color(0xFF6750A4); // Mihon-ish violet

  static ThemeData light() {
    return ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: seed),
      visualDensity: VisualDensity.standard,
    );
  }

  static ThemeData dark({bool amoled = false}) {
    final scheme = ColorScheme.fromSeed(
      seedColor: seed,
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
