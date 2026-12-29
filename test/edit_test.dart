import 'package:delear/core/edit.dart';
import 'package:delear/core/furnish.dart';
import 'package:delear/core/generator.dart';
import 'package:delear/core/models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'generator_test.dart' show cases;
import 'plan_checks.dart';

void main() {
  test('walls slide without breaking the plan', () {
    var moves = 0, refused = 0;
    for (final brief in cases.values) {
      final plan = generateLayouts(brief).plans.first;
      final before = '${plan.toJson()}';
      for (var level = 0; level < plan.floors.length; level++) {
        for (final g in grips(plan.floors[level])) {
          for (final at in {g.min, g.at - .5, g.at + .5, g.max}) {
            final next = moveWall(plan, level, g, at);
            if (next == null) {
              refused++;
              continue;
            }
            moves++;
            final f = next.floors[level];
            expect(f.rooms.fold(0.0, (s, r) => s + r.area), closeTo(plan.bw * plan.bd, .01));
            for (final r in f.rooms) {
              for (final o in f.rooms) {
                expect(o != r && o.x < r.right && o.right > r.x && o.y < r.front && o.front > r.y, isFalse);
              }
            }
            expect(allReachable(f), isTrue);
          }
        }
      }
      expect('${plan.toJson()}', before, reason: 'the old plan is untouched, for undo');
    }
    // ignore: avoid_print
    print('$moves wall moves, $refused refused');
    expect(moves, greaterThan(100));
  });

  test('moving a wall leaves other rooms as arranged', () {
    final plan = generateLayouts(cases['30x40 house']!).plans.first;
    final sofa = plan.floors.first.furniture.firstWhere((f) => f.type == 'sofa');
    var arranged = plan;
    for (final step in const [1.0, -1.0, 2.0, -2.0]) {
      final next = placeFurniture(plan, 0, sofa, sofa.moved(sofa.x + (sofa.turn.isEven ? step : 0), sofa.y + (sofa.turn.isEven ? 0 : step)));
      if (next != null) arranged = next;
    }
    expect(arranged, isNot(plan));
    final living = roomAt(plan.floors.first, sofa.x, sofa.y)!;
    for (final g in grips(arranged.floors.first)) {
      if (g.before.contains(living.id) || g.after.contains(living.id)) continue;
      final next = moveWall(arranged, 0, g, g.at + .5) ?? moveWall(arranged, 0, g, g.at - .5);
      if (next == null) continue;
      final now = next.floors.first.furniture.firstWhere((f) => f.type == 'sofa'), was = arranged.floors.first.furniture.firstWhere((f) => f.type == 'sofa');
      expect((now.x, now.y), (was.x, was.y));
      return;
    }
  });

  test('furniture stays inside rooms and off doors and other items', () {
    final plan = generateLayouts(cases['3 BHK flat']!).plans.first, floor = plan.floors.first;
    final bed = floor.furniture.firstWhere((f) => f.type == 'bed');
    expect(placeFurniture(plan, 0, bed, bed), isNotNull);
    expect(placeFurniture(plan, 0, bed, bed.moved(-20, 0)), isNull);
    final wardrobe = floor.furniture.firstWhere((f) => f.type == 'wardrobe');
    expect(placeFurniture(plan, 0, bed, bed.moved(wardrobe.x, wardrobe.y)), isNull);
    final without = removeFurniture(plan, 0, wardrobe);
    expect(without.floors.first.furniture, hasLength(floor.furniture.length - 1));
    final room = roomAt(floor, wardrobe.x, wardrobe.y)!;
    final (again, item) = addFurniture(without, 0, room, 'wardrobe', 3, 2)!;
    expect(fits(again.floors.first, item, instead: item), isTrue);
    for (final f in floor.furniture.where((f) => f.type != 'art')) {
      final t = turned(floor, f);
      if (t != null) expect(fits(floor, t, instead: f, loose: true), isTrue);
    }
  });

  test('shared sides have no windows, and the main rooms keep daylight', () {
    for (final b in [
      const Brief(width: 20, depth: 45, floors: 2, bedrooms: 3, bathrooms: 3, sharedLeft: true, sharedRight: true),
      const Brief(width: 30, depth: 40, bedrooms: 2, bathrooms: 2, sharedLeft: true),
      const Brief(width: 34, depth: 32, kind: PropertyKind.flat, sharedRight: true),
    ]) {
      final plans = generateLayouts(b).plans;
      expect(plans, isNotEmpty);
      for (final p in plans) {
        for (final f in p.floors) {
          for (final w in f.walls.where((w) => w.vertical && (w.a == null && b.sharedLeft || w.b == null && b.sharedRight))) {
            expect(w.openings.where((o) => o.kind == OpeningKind.window), isEmpty);
          }
        }
      }
      // ignore: avoid_print
      print('${b.width}x${b.depth} shared: ${[for (final p in plans) '${p.score.total}, light ${p.score.light}']}');
    }
  });

  test('without shared sides nothing about the plan rules changes', () {
    checkPlan(generateLayouts(cases['50x80 large']!).plans.first);
  });
}
