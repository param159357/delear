import 'dart:convert';
import 'dart:io';

import 'package:delear/core/generator.dart';
import 'package:delear/core/models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'plan_checks.dart';

final cases = <String, Brief>{
  '30x40 house': const Brief(width: 30, depth: 40, bedrooms: 2, bathrooms: 2),
  '30x40 duplex, parking, pooja': const Brief(width: 30, depth: 40, floors: 2, bedrooms: 3, bathrooms: 3, parking: true, pooja: true),
  '20x40 narrow duplex': const Brief(width: 20, depth: 40, floors: 2, bedrooms: 3, bathrooms: 3, facing: Facing.north),
  '40x60 three floors': const Brief(width: 40, depth: 60, floors: 3, bedrooms: 5, bathrooms: 6, parking: true, openFront: 5, openBack: 3, openSides: 3, facing: Facing.south),
  '50x80 large': const Brief(width: 50, depth: 80, floors: 2, bedrooms: 5, bathrooms: 5, parking: true, pooja: true, openFront: 10, openBack: 5, openSides: 4),
  '2 BHK flat': const Brief(width: 32, depth: 30, kind: PropertyKind.flat, bedrooms: 2, bathrooms: 2),
  '3 BHK flat': const Brief(width: 42, depth: 34, kind: PropertyKind.flat, bedrooms: 3, bathrooms: 3, pooja: true, facing: Facing.west),
  '1 BHK flat': const Brief(width: 20, depth: 26, kind: PropertyKind.flat, bedrooms: 1, bathrooms: 1),
  '15x50 row house': const Brief(width: 15, depth: 50, floors: 2, bedrooms: 2, bathrooms: 2, facing: Facing.west),
};

void main() {
  for (final MapEntry(key: name, value: brief) in cases.entries) {
    test('$name gives valid, varied plans', () {
      final clock = Stopwatch()..start();
      final result = generateLayouts(brief);
      // ignore: avoid_print
      print('$name: ${result.plans.length} plans in ${clock.elapsedMilliseconds} ms, scores ${[for (final p in result.plans) '${p.score.total}(${p.score.space}/${p.score.light}/${p.score.flow}/${p.score.vastu})']}');
      expect(result.plans.length, greaterThanOrEqualTo(2), reason: result.problem);
      result.plans.forEach(checkPlan);
      Directory('build/fixtures').createSync(recursive: true);
      File('build/fixtures/${name.replaceAll(RegExp('[^a-z0-9]+', caseSensitive: false), '_')}.json')
          .writeAsStringSync(jsonEncode([for (final p in result.plans) p.toJson()]));
    });
  }

  test('impossible briefs explain themselves and suggest a fix', () {
    final r = generateLayouts(const Brief(width: 20, depth: 30, bedrooms: 5, bathrooms: 5));
    expect(r.plans, isEmpty);
    expect(r.problem, isNotNull);
    expect(r.suggestion, isNotNull);
    expect(generateLayouts(r.suggestion!).plans, isNotEmpty);
    expect(generateLayouts(const Brief(width: 5, depth: 30)).problem, contains('12 ft'));
  });

  test('compass bearings follow the facing direction', () {
    expect(bearingOf(0, 1, Facing.east), 90); // the road side of an east-facing home
    expect(bearingOf(1, 0, Facing.north), 270);
    expect(bearingOf(1, 0, Facing.south), 90);
  });

  test('a brief survives being saved', () {
    final b = cases['50x80 large']!;
    expect(Brief.fromJson(jsonDecode(jsonEncode(b.toJson())) as Map<String, dynamic>).toJson(), b.toJson());
  });
}
