import 'package:flutter/material.dart';

const ink = Color(0xFF17324D), sun = Color(0xFFF2B134), paper = Color(0xFFF3F6F8), line = Color(0xFFD3DCE3);

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: ink, primary: ink, secondary: sun, surface: Colors.white);
  final base = ThemeData(colorScheme: scheme, scaffoldBackgroundColor: paper);
  RoundedRectangleBorder round(double r) => RoundedRectangleBorder(borderRadius: BorderRadius.circular(r));
  return base.copyWith(
    appBarTheme: const AppBarTheme(backgroundColor: paper, foregroundColor: ink, scrolledUnderElevation: 0, centerTitle: false),
    textTheme: base.textTheme.apply(bodyColor: ink, displayColor: ink),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(minimumSize: const Size(64, 52), shape: round(14))),
    outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(minimumSize: const Size(64, 52), shape: round(14))),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: line)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: line)),
    ),
    cardTheme: CardThemeData(color: Colors.white, elevation: 0, margin: EdgeInsets.zero, clipBehavior: Clip.antiAlias, shape: round(16)),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}

/// 12.5 -> 12' 6", or metres.
String length(double feet, {required bool metric}) {
  if (metric) return '${(feet * 0.3048).toStringAsFixed(2)} m';
  final inches = (feet * 12).round();
  return inches % 12 == 0 ? "${inches ~/ 12}'" : "${inches ~/ 12}' ${inches % 12}\"";
}

String areaText(double sqft, {required bool metric}) =>
    metric ? '${(sqft * 0.092903).toStringAsFixed(1)} m²' : '${sqft.round()} sq ft';

String floorName(int level) => level == 0 ? 'Ground' : 'Floor $level';
