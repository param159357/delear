import 'package:delear/core/models.dart';
import 'package:flutter_test/flutter_test.dart';

void checkPlan(HomePlan plan) {
  final b = plan.brief;
  final all = [for (final f in plan.floors) ...f.rooms];
  expect(plan.floors, hasLength(b.floors));
  expect(all.where((r) => r.type == RoomType.bedroom), hasLength(b.bedrooms));
  expect(all.where((r) => r.type == RoomType.bath), hasLength(b.bathrooms));
  expect(all.where((r) => r.type == RoomType.kitchen), hasLength(1));
  if (b.pooja) expect(all.where((r) => r.type == RoomType.pooja), hasLength(1));
  if (b.parking) expect(plan.carInYard || all.any((r) => r.type == RoomType.parking), isTrue);

  for (final f in plan.floors) {
    // Rooms tile the footprint exactly: no overlaps, no gaps.
    expect(f.rooms.fold(0.0, (s, r) => s + r.area), closeTo(plan.bw * plan.bd, .01));
    for (final r in f.rooms) {
      expect(r.x >= plan.bx && r.y >= plan.by && r.right <= plan.bx + plan.bw && r.front <= plan.by + plan.bd, isTrue);
      expect(r.x >= 0 && r.y >= 0 && r.right <= b.width && r.front <= b.depth, isTrue, reason: 'inside the plot');
      for (final o in f.rooms) {
        if (o == r) continue;
        expect(o.x < r.right && o.right > r.x && o.y < r.front && o.front > r.y, isFalse, reason: '${r.name} overlaps ${o.name}');
      }
      if (r.type == RoomType.bedroom) expect(r.w >= 8.5 && r.d >= 8.5, isTrue, reason: '${r.name} ${r.w}x${r.d}');
      if (r.type == RoomType.bath) expect(r.w >= 4 && r.d >= 4, isTrue, reason: '${r.name} ${r.w}x${r.d}');
    }
    // Every room can be walked to from the living room or lounge.
    final live = f.rooms.firstWhere((r) => r.type == RoomType.living || r.type == RoomType.lounge);
    final reached = {live.id}, queue = [live.id];
    while (queue.isNotEmpty) {
      final at = queue.removeLast();
      final next = <String?>[
        for (final w in f.walls)
          if ((w.a == at || w.b == at) && w.openings.any((o) => o.walkable)) w.a == at ? w.b : w.a,
        for (final o in f.rooms)
          if (_openTo(f, f.room(at)!, o)) o.id,
      ];
      for (final n in next) {
        if (n != null && reached.add(n)) queue.add(n);
      }
    }
    for (final r in f.rooms) {
      if (r.type != RoomType.parking) expect(reached, contains(r.id), reason: 'cannot reach ${r.name}');
      if (r.type == RoomType.bedroom || r.type == RoomType.living) {
        expect(f.walls.any((w) => (w.a == r.id || w.b == r.id) && w.openings.any((o) => o.kind == OpeningKind.window || o.kind == OpeningKind.slider)),
            isTrue, reason: '${r.name} has no daylight');
      }
      final has = f.furniture.where((i) => i.x > r.x && i.x < r.right && i.y > r.y && i.y < r.front).map((i) => i.type);
      if (r.type == RoomType.bedroom) expect(has, contains('bed'), reason: '${r.name} ${r.w}x${r.d}');
      if (r.type == RoomType.kitchen) expect(has, contains('counter'), reason: '${r.w}x${r.d}');
      if (r.type == RoomType.bath) expect(has, contains('wc'), reason: '${r.w}x${r.d}');
      if (r.type == RoomType.living) expect(has, contains('sofa'), reason: '${r.w}x${r.d}');
    }
    for (final w in f.walls) {
      for (final (i, o) in w.openings.indexed) {
        expect(o.from >= 0 && o.to <= w.length + .001 && o.width > 1, isTrue);
        if (i > 0) expect(o.from >= w.openings[i - 1].to, isTrue);
      }
    }
  }
  expect(plan.floors.first.walls.expand((w) => w.openings).where((o) => o.kind == OpeningKind.entrance), hasLength(1));
  // Stairs line up on every floor.
  if (b.floors > 1) {
    final stairs = [for (final f in plan.floors) f.rooms.firstWhere((r) => r.type == RoomType.stair)];
    expect({for (final s in stairs) (s.x, s.y, s.w, s.d)}, hasLength(1));
  }
}

bool _openTo(FloorPlan f, Room a, Room b) {
  if (a == b || f.walls.any((w) => {w.a, w.b}.containsAll([a.id, b.id]))) return false;
  final x = (a.right < b.right ? a.right : b.right) - (a.x > b.x ? a.x : b.x);
  final y = (a.front < b.front ? a.front : b.front) - (a.y > b.y ? a.y : b.y);
  return (x == 0 && y > 0) || (y == 0 && x > 0);
}
