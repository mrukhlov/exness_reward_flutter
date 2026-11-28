import 'package:flutter/material.dart';

abstract final class AppTheme {
  static const accent = Color(0xFFFFD00B);
  static final light = _build(Brightness.light);
  static final dark = _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) => ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: accent,
      brightness: brightness,
    ),
    fontFamily: 'Manrope',
    appBarTheme: const AppBarTheme(centerTitle: false, elevation: 0),
  );
}
