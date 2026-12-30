import 'package:delear/core/checks.dart';
import 'package:delear/core/design.dart';
import 'package:delear/core/edit.dart';
import 'package:delear/core/electrical.dart';
import 'package:delear/core/furnish.dart';
import 'package:delear/core/generator.dart';
import 'package:delear/core/looks.dart';
import 'package:delear/core/models.dart';
import 'package:delear/core/quantities.dart';
import 'package:delear/core/vastu.dart';
import 'package:flutter_test/flutter_test.dart';

import 'generator_test.dart' show cases;

void main() {
  final plans = {for (final e in cases.entries) e.key: generateLayouts(e.value).plans.first};
  final house = plans['30x40 house']!;

  test('every piece can be added somewhere, turned, moved and kept', () {
    // A bare hall with space for anything.
    final (small, id) = addRoom(emptyPlan(const Brief(width: 40, depth: 40, kind: PropertyKind.flat, bedrooms: 0, bathrooms: 0, facing: Facing.east)), 0, RoomType.living)!;
    final hall = resizeRoom(small, 0, id, 0, 0, 40, 40)!;
    final room = hall.floors.first.rooms.firstWhere((r) => r.type == RoomType.living);
    for (final (label, type, w, d) in catalogue) {
      final made = addFurniture(hall, 0, room, type, w, d);
      expect(made, isNotNull, reason: label);
      if (made == null) continue;
      final f = made.$2, floor = made.$1.floors.first;
      if (f.hangs) expect(onWall(floor, f), isTrue, reason: label);
      // Windows leave some of the wall out for things that hang.
      final spots = [for (var x = room.x + 4; x < room.right - 4; x += 2) snap(floor, f.moved(x, room.y + (f.hangs ? 1 : 12)))];
      expect(spots.where((to) => placeFurniture(made.$1, 0, f, to) != null), isNotEmpty, reason: 'moving $label');
    }
    // A carpet lies under a sofa; a second sofa cannot.
    final sofa = addFurniture(hall, 0, room, 'sofa', 7, 3)!, rug = addFurniture(sofa.$1, 0, room, 'rug', 8, 5.5)!;
    expect(placeFurniture(rug.$1, 0, rug.$2, rug.$2.moved(sofa.$2.x, sofa.$2.y + 1.5)), isNotNull);
    final other = addFurniture(sofa.$1, 0, room, 'sofa', 7, 3)!;
    expect(placeFurniture(other.$1, 0, other.$2, other.$2.moved(sofa.$2.x, sofa.$2.y)), isNull);
    // ignore: avoid_print
    print('${catalogue.length} pieces');
  });

  test('looks change colours only, and rearranging keeps doors free', () {
    final living = house.floors.first.rooms.firstWhere((r) => r.type == RoomType.living);
    String places(HomePlan p) => [for (final f in p.floors) for (final i in f.furniture) '${i.type}${i.x},${i.y},${i.turn}'].join(';');
    for (final l in looks) {
      final one = dress(house, 0, living.id, l), all = dress(house, 0, living.id, l, everywhere: true);
      expect(places(one), places(house));
      expect(places(all), places(house));
      expect(one.floors.first.room(living.id)!.walls!.color, l.wall);
      expect(all.floors.first.rooms.where((r) => r.walls?.color == l.wall).length, greaterThan(1));
    }
    var changed = 0;
    for (final p in plans.values) {
      for (final f in p.floors) {
        for (final r in f.rooms) {
          final next = rearrange(p, f.level, r.id);
          if (next == null) continue;
          changed++;
          expect(places(next), isNot(places(p)));
          expect(allReachable(next.floors[f.level]), isTrue);
          expect(clearRoom(next, f.level, r.id).floors[f.level].furniture.where((i) => roomAt(f, i.x, i.y)?.id == r.id), isEmpty);
        }
      }
    }
    // ignore: avoid_print
    print('$changed rooms rearranged');
    expect(changed, greaterThan(10));
  });

  test('Vastu directions follow the facing', () {
    // With the road on the east, the top of the plan is west and its right side is north.
    final p = HomePlan(Brief.fromJson({...house.brief.toJson(), 'facing': 'east'}), house.floors, house.score, house.title, bx: 0, by: 0, bw: 30, bd: 30, carInYard: false);
    expect(zones[zoneAt(p, 15, 29)], 'East');
    expect(zones[zoneAt(p, 15, 1)], 'West');
    expect({zones[zoneAt(p, 29, 15)], zones[zoneAt(p, 1, 15)]}, {'North', 'South'});
    expect(zones[zoneAt(p, 29, 15)], 'North');
  });

  test('every plan gets a Vastu report, checks, wiring and materials', () {
    for (final MapEntry(key: name, value: p) in plans.entries) {
      final score = vastuScore(p);
      expect(score, inInclusiveRange(0, 100));
      expect(vastuNotes(p).first.what, 'Main door', reason: name);
      for (final f in vastuFixes(p)) {
        expect(vastuScore(f.plan), greaterThan(score));
        expect(advice(f.plan).length, lessThanOrEqualTo(advice(p).length));
      }
      final checks = homeChecks(p);
      expect(checks.length, greaterThan(6));
      for (final f in p.floors) {
        final points = electricalPoints(f);
        for (final r in f.rooms) {
          final mine = points.where((e) => e.room.id == r.id);
          expect(mine.map((e) => e.kind), containsAll([PointKind.light, PointKind.board]), reason: '$name ${r.name}');
          expect(mine.every((e) => e.x > r.x && e.x < r.right && e.y > r.y && e.y < r.front), isTrue, reason: '$name ${r.name}');
        }
      }
      final m = {for (final m in materials(p)) m.name: m};
      expect(m['Floor tiles']!.low, inInclusiveRange(p.builtArea * .5, p.builtArea * 1.2), reason: name);
      if (!p.brief.isFlat) expect(m['Bricks']!.low / p.builtArea, inInclusiveRange(5, 20), reason: name);
      // ignore: avoid_print
      print('$name: Vastu $score, ${checks.where((c) => !c.ok).map((c) => c.title).toList()}, load ${connectedLoad(p).toStringAsFixed(1)} kW, bricks ${m['Bricks']?.amount}, fixes ${vastuFixes(p).map((f) => f.text).toList()}');
    }
  });

  test('outside colours are kept and can be taken away', () {
    final b = house.brief.fronted('#d29a78', '#f0e2cb');
    expect(Brief.fromJson(b.toJson()).frontWall, '#d29a78');
    expect(b.copyWith(floors: 2).frontTrim, '#f0e2cb');
    expect(b.fronted(null, null).toJson(), house.brief.toJson());
    expect((house.withBrief(b).toJson()['front'] as Map)['wall'], '#d29a78');
  });
}
