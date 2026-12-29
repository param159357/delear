import 'dart:convert';

import 'package:delear/core/design.dart';
import 'package:delear/core/generator.dart';
import 'package:delear/core/models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'generator_test.dart' show cases;

/// Nothing overlaps, leaves the plot, or hangs outside its wall.
void sound(HomePlan p) {
  for (final f in p.floors) {
    for (final r in f.rooms) {
      expect(inPlot(p.brief, r), isTrue, reason: '${r.name} is off the plot');
      for (final o in f.rooms) {
        expect(o != r && o.overlaps(r), isFalse, reason: '${r.name} overlaps ${o.name}');
      }
    }
    for (final w in f.walls) {
      var at = 0.0;
      for (final o in w.openings) {
        expect(o.from, greaterThanOrEqualTo(at - .001), reason: 'openings overlap');
        expect(o.to, lessThanOrEqualTo(w.length + .001));
        at = o.to;
      }
    }
    for (final i in f.furniture.where((i) => i.type != 'art')) {
      expect(f.rooms.any((r) => i.x >= r.x && i.x <= r.right && i.y >= r.y && i.y <= r.front), isTrue, reason: '${i.type} stands outside');
    }
  }
  expect(jsonEncode([for (final f in p.floors) FloorPlan.fromJson(jsonDecode(jsonEncode(f.toJson())) as Map<String, dynamic>).toJson()]),
      jsonEncode([for (final f in p.floors) f.toJson()]), reason: 'it can be saved');
}

void main() {
  test('a home can be drawn from an empty plot', () {
    var p = emptyPlan(const Brief(width: 30, depth: 40, bedrooms: 0, bathrooms: 0));
    expect(advice(p), hasLength(1));
    for (final t in const [RoomType.living, RoomType.dining, RoomType.kitchen, RoomType.bedroom, RoomType.bath, RoomType.passage, RoomType.balcony]) {
      final (next, id) = addRoom(p, 0, t)!;
      p = next;
      expect(p.floors.first.room(id)!.type, t);
      sound(p);
    }
    final f = p.floors.first;
    expect(f.walls.expand((w) => w.openings).where((o) => o.kind == OpeningKind.entrance), hasLength(1));
    expect(f.furniture.any((i) => i.type == 'bed'), isTrue);
    expect(p.brief.bedrooms, 1);
    p = addFloor(p, copy: true)!;
    sound(p);
    expect(p.floors, hasLength(2));
    final a = p.floors[0].ofType(RoomType.stair)!, b = p.floors[1].ofType(RoomType.stair)!;
    expect((a.x, a.y, a.w, a.d), (b.x, b.y, b.w, b.d));
    expect(removeTopFloor(p)!.floors, hasLength(1));
    // An empty upper floor is fine too.
    sound(addFloor(removeTopFloor(p)!, copy: false)!);
  });

  test('walls, doors and windows are all adjustable', () {
    var p = generateLayouts(cases['30x40 house']!).plans.first;
    FloorPlan f() => p.floors.first;
    final kitchen = f().ofType(RoomType.kitchen)!, dining = f().ofType(RoomType.dining)!;
    p = setWall(p, 0, kitchen.id, dining.id, false);
    expect(f().walls.any((w) => {w.a, w.b}.containsAll([kitchen.id, dining.id])), isFalse);
    p = setWall(p, 0, kitchen.id, dining.id, true);
    final wall = f().walls.firstWhere((w) => {w.a, w.b}.containsAll([kitchen.id, dining.id]));
    expect(wall.openings, isNotEmpty, reason: 'a wall put back gets a way through');
    final out = f().walls.firstWhere((w) => w.kind == WallKind.external && w.length > 10 && w.openings.any((o) => o.kind == OpeningKind.window));
    final win = out.openings.firstWhere((o) => o.kind == OpeningKind.window);
    p = changeOpening(p, 0, out, win, null)!;
    sound(p);
    final same = f().walls.firstWhere((w) => w.vertical == out.vertical && w.at == out.at && w.from == out.from);
    expect(same.openings, hasLength(out.openings.length - 1));
    final (added, o) = addOpening(p, 0, same, OpeningKind.window, same.length / 2)!;
    p = added;
    sound(p);
    final again = f().walls.firstWhere((w) => w.openings.contains(o));
    p = changeOpening(p, 0, again, o, Opening(o.kind, o.from + .5, o.to - .5, 3, 6.5))!;
    sound(p);
    // Moving the front door leaves exactly one.
    final (doored, _) = addOpening(p, 0, f().walls.firstWhere((w) => w.kind == WallKind.external && w.length > 9 && w.openings.isEmpty, orElse: () => again), OpeningKind.entrance, 4)!;
    expect(doored.floors.first.walls.expand((w) => w.openings).where((o) => o.kind == OpeningKind.entrance), hasLength(1));
  });

  test('doors, windows and furniture stay put when another room changes', () {
    final p = generateLayouts(cases['3 BHK flat']!).plans.first;
    final next = renameRoom(p, 0, p.floors.first.rooms.first.id, 'Hall');
    expect(next.floors.first.rooms.first.name, 'Hall');
    final painted = coverRoom(next, 0, next.floors.first.rooms.first.id, walls: true, surface: const Surface(color: '#aabbcc'));
    expect(painted.floors.first.rooms.first.walls!.color, '#aabbcc');
    expect(coverRoom(painted, 0, painted.floors.first.rooms.first.id, walls: true).floors.first.rooms.first.walls, isNull);
    expect(jsonEncode(painted.floors.first.walls.map((w) => w.toJson()).toList()), jsonEncode(p.floors.first.walls.map((w) => w.toJson()).toList()));
  });

}
