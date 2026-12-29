import 'dart:math' as math;

import 'package:delear/core/design.dart';
import 'package:delear/core/edit.dart';
import 'package:delear/core/generator.dart';
import 'package:delear/core/models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'design_test.dart' show sound;
import 'generator_test.dart' show cases;

void main() {
  test('hundreds of random changes never break a home', () {
    final random = math.Random(7);
    var done = 0, refused = 0;
    for (final name in const ['30x40 duplex, parking, pooja', '20x40 narrow duplex', '3 BHK flat', '50x80 large', 'metric']) {
      var p = generateLayouts(cases[name] ?? const Brief(width: 9.2 / .3048, depth: 12.35 / .3048, floors: 2, bedrooms: 3, bathrooms: 3)).plans.first;
      for (var i = 0; i < 160; i++) {
        final level = random.nextInt(p.floors.length), f = p.floors[level];
        if (f.rooms.isEmpty) break;
        final r = f.rooms[random.nextInt(f.rooms.length)], w = f.walls[random.nextInt(f.walls.length)];
        double step() => (random.nextInt(9) - 4) / 2;
        final next = switch (random.nextInt(12)) {
          0 => moveRoom(p, level, r.id, r.x + step(), r.y + step()),
          1 || 2 => resizeRoom(p, level, r.id, r.x, r.y, r.w + step(), r.d + step()),
          10 => swapRooms(p, level, r.id, f.rooms[random.nextInt(f.rooms.length)].id),
          3 => addRoom(p, level, RoomType.values[random.nextInt(RoomType.values.length)])?.$1,
          4 => f.rooms.length > 5 ? removeRoom(p, level, r.id) : null,
          5 => splitRoom(p, level, r.id)?.$1,
          6 => retypeRoom(p, level, r.id, RoomType.values[random.nextInt(RoomType.values.length)]),
          7 => setWall(p, level, w.a, w.b, random.nextBool()),
          8 => addOpening(p, level, w, OpeningKind.values[random.nextInt(5)], random.nextDouble() * w.length)?.$1,
          9 => w.openings.isEmpty ? null : changeOpening(p, level, w, w.openings.first, random.nextBool() ? null : w.openings.first.at(w.openings.first.from + 1, w.openings.first.to + 1.5)),
          _ => () {
              final g = grips(f);
              return g.isEmpty ? null : moveWall(p, level, g.first, g.first.at + step());
            }(),
        };
        if (next == null) {
          refused++;
          continue;
        }
        done++;
        p = next;
        sound(p);
        advice(p);
      }
    }
    // ignore: avoid_print
    print('$done changes, $refused refused');
    expect(done, greaterThan(250));
  });
}
