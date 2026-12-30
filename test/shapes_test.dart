import 'dart:convert';
import 'dart:io';

import 'package:delear/core/design.dart';
import 'package:delear/core/generator.dart';
import 'package:delear/core/models.dart';
import 'package:delear/core/plot.dart';
import 'package:flutter_test/flutter_test.dart';

import 'plan_checks.dart';

Brief onShape(List<Corner> o, {int floors = 1, int beds = 2, int baths = 2, bool parking = false, bool pooja = false, double front = 0, double sides = 0, PropertyKind kind = PropertyKind.house}) =>
    Brief(width: outlineWidth(o), depth: outlineDepth(o), outline: o, floors: floors, bedrooms: beds, bathrooms: baths, parking: parking, pooja: pooja, openFront: front, openSides: sides, kind: kind);

final shapes = <String, Brief>{
  'narrower at the back': onShape(fourSides(40, 51, 28, 50)!, beds: 2),
  'four different sides': onShape(fourSides(35, 48, 42, 55)!, floors: 2, beds: 3, baths: 3, parking: true),
  'L shape': onShape(cutCorner(45, 50, 1, 18, 22), beds: 3, pooja: true),
  'L shape at the front': onShape(cutCorner(40, 55, 3, 14, 18), floors: 2, beds: 3, baths: 3, front: 3, sides: 2),
  'triangle': onShape(tidy([(0, 60), (60, 60), (20, 0)]), beds: 2),
  'five corners': onShape(tidy([(0, 0), (28, 0), (42, 14), (42, 50), (0, 50)]), floors: 2, beds: 4, baths: 3, parking: true, pooja: true),
  'odd flat': onShape(cutCorner(38, 36, 0, 10, 12), beds: 2, kind: PropertyKind.flat),
};

void main() {
  for (final MapEntry(key: name, value: brief) in shapes.entries) {
    test('$name gets homes that stay inside the plot', () {
      final clock = Stopwatch()..start();
      final r = generateLayouts(brief);
      // ignore: avoid_print
      print('$name: ${r.plans.length} plans in ${clock.elapsedMilliseconds} ms, ${[for (final p in r.plans) '${p.score.total} on ${(100 * p.floors.first.rooms.fold(0.0, (s, r) => s + r.area) / plotArea(brief)).round()}%${p.carInYard ? ' yard' : ''}']} ${r.problem ?? ''}');
      File('build/shape_${name.replaceAll(' ', '_')}.json').writeAsStringSync(jsonEncode([for (final p in r.plans) p.toJson()]));
      expect(r.plans, isNotEmpty, reason: r.problem);
      for (final p in r.plans) {
        checkPlan(p);
        for (final f in p.floors) {
          for (final room in f.rooms) {
            expect(plotHolds(brief, room.x, room.y, room.w, room.d, spaced: true), isTrue, reason: room.name);
          }
        }
      }
      // Hand edits respect the outline too.
      final p = r.plans.first, room = p.floors.first.rooms.first;
      expect(moveRoom(p, 0, room.id, -5, room.y), isNull);
    });
  }

  test('four sides close, or say that they cannot', () {
    final o = fourSides(30, 40, 30, 40)!;
    expect(outlineArea(o), closeTo(1200, .5));
    expect(fourSides(30, 10, 10, 60), isNull);
    final d = fourSides(30, 40, 35, 45, 52)!;
    expect([for (var i = 0; i < 4; i++) sideLength(d, i)]..sort(), [closeTo(30, .05), closeTo(35, .05), closeTo(40, .05), closeTo(45, .05)]);
  });

  test('crossed sides are refused, and an outline survives saving', () {
    final b = onShape([(0, 0), (40, 50), (40, 0), (0, 50)]);
    expect(b.validate(), contains('cross'));
    final l = shapes['L shape']!;
    expect(Brief.fromJson(jsonDecode(jsonEncode(l.toJson())) as Map<String, dynamic>).outline, l.outline);
    expect(l.copyWith(floors: 2).outline, l.outline);
  });
}
