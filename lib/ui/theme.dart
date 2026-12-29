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

/// The units people measure property with.
enum Unit {
  ft('Feet', 'ft', 1),
  ftin('Feet + inches', 'ft', 1),
  m('Metres', 'm', .3048),
  cm('Centimetres', 'cm', 30.48),
  inch('Inches', 'in', 12),
  yd('Yards (gaj)', 'yd', 1 / 3);

  const Unit(this.label, this.short, this.perFoot);
  final String label, short;
  final double perFoot;

  double toFeet(double v) => v / perFoot;
}

/// 2.50 -> 2.5, 3.00 -> 3.
String plain(double v, [int places = 2]) {
  final s = v.toStringAsFixed(places);
  return s.contains('.') ? s.replaceFirst(RegExp(r'\.?0+$'), '') : s;
}

/// 12.5 -> 12' 6" in feet, or the same length in another unit.
String length(double feet, {required Unit unit}) {
  switch (unit) {
    case Unit.ft || Unit.ftin:
      final inches = (feet * 12).round();
      return inches % 12 == 0 ? "${inches ~/ 12}'" : "${inches ~/ 12}' ${inches % 12}\"";
    case Unit.m:
      return '${(feet * .3048).toStringAsFixed(2)} m';
    case Unit.cm || Unit.inch:
      return '${(feet * unit.perFoot).round()} ${unit.short}';
    case Unit.yd:
      return '${plain(feet / 3)} yd';
  }
}

String areaText(double sqft, {required Unit unit}) => switch (unit) {
      Unit.m || Unit.cm => '${(sqft * .092903).toStringAsFixed(1)} m²',
      Unit.yd => '${(sqft / 9).round()} gaj',
      _ => '${sqft.round()} sq ft',
    };

String floorName(int level) => level == 0 ? 'Ground' : 'Floor $level';
