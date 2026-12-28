/// Changes made by hand to a finished plan. Every function returns a new plan
/// and leaves the old one alone, which is what makes undo simple.
library;

import 'dart:math' as math;

import 'furnish.dart';
import 'generator.dart';
import 'models.dart';
import 'walls.dart';

/// A straight run of inner wall that can slide, with the rooms on both sides.
class WallGrip {
  const WallGrip(this.vertical, this.at, this.from, this.to, this.before, this.after, this.min, this.max);
  final bool vertical;
  final double at, from, to, min, max;
  final Set<String> before, after;

  double get mid => (from + to) / 2;
}

/// All the walls of a floor that can be moved.
List<WallGrip> grips(FloorPlan floor) {
  final out = <WallGrip>[];
  for (final w in floor.walls) {
    final a = floor.room(w.a), b = floor.room(w.b);
    if (a == null || b == null) continue;
    if (out.any((g) => g.vertical == w.vertical && g.at == w.at && g.from <= w.from && g.to >= w.to)) continue;
    final g = _grip(floor, w);
    if (g != null) out.add(g);
  }
  return out;
}

WallGrip? _grip(FloorPlan floor, Wall w) {
  final v = w.vertical;
  double lo(Room r) => v ? r.x : r.y;
  double hi(Room r) => v ? r.right : r.front;
  double from(Room r) => v ? r.y : r.x;
  double to(Room r) => v ? r.front : r.right;

  // Rooms sharing the line move together, so no gap or overlap can appear.
  var s = w.from, e = w.to;
  final before = <Room>{}, after = <Room>{};
  while (true) {
    final n = before.length + after.length;
    for (final r in floor.rooms) {
      if (to(r) <= s || from(r) >= e) continue;
      if (hi(r) == w.at) before.add(r);
      if (lo(r) == w.at) after.add(r);
    }
    for (final r in [...before, ...after]) {
      s = math.min(s, from(r));
      e = math.max(e, to(r));
    }
    if (before.length + after.length == n) break;
  }
  // Stairs must stay in line on every floor.
  if ([...before, ...after].any((r) => r.type == RoomType.stair)) return null;
  double spare(Room r) => math.max(0, hi(r) - lo(r) - _least(r, v));
  final min = w.at - before.map(spare).reduce(math.min), max = w.at + after.map(spare).reduce(math.min);
  if (max - min < .5) return null;
  return WallGrip(v, w.at, s, e, {for (final r in before) r.id}, {for (final r in after) r.id}, min, max);
}

double _least(Room r, bool across) {
  final other = across ? r.d : r.w;
  return switch (r.type) {
    RoomType.living => 9,
    RoomType.bedroom => 8.5,
    RoomType.lounge => 8,
    RoomType.kitchen || RoomType.study => 6,
    // Room for a car one way or the other.
    RoomType.parking => other >= 14 ? 8.5 : 14,
    RoomType.bath => 4,
    RoomType.dressing || RoomType.pooja => 3.5,
    RoomType.passage || RoomType.balcony || RoomType.store || RoomType.stair => 3,
  };
}

/// Slides a wall to [at] feet. Null when a room would lose its door or size.
HomePlan? moveWall(HomePlan plan, int level, WallGrip g, double at) {
  final to = (at * 2).roundToDouble() / 2;
  if (to < g.min || to > g.max) return null;
  if (to == g.at) return plan;
  final old = plan.floors[level], by = to - g.at;
  final floor = FloorPlan(level, [
    for (final r in old.rooms)
      if (g.before.contains(r.id))
        Room(r.id, r.type, r.x, r.y, r.w + (g.vertical ? by : 0), r.d + (g.vertical ? 0 : by), owner: r.owner, name: r.name)
      else if (g.after.contains(r.id))
        Room(r.id, r.type, r.x + (g.vertical ? by : 0), r.y + (g.vertical ? 0 : by), r.w - (g.vertical ? by : 0), r.d - (g.vertical ? 0 : by),
            owner: r.owner, name: r.name)
      else
        r,
  ]);
  buildWalls(floor, plan.brief);
  if (!allReachable(floor)) return null;

  // Rooms that kept their shape and doors keep their furniture as arranged.
  final changed = {for (final r in floor.rooms) if (_outline(old, r.id) != _outline(floor, r.id)) r.id};
  for (final f in old.furniture) {
    final room = roomAt(old, f.x, f.y);
    if (room != null && !changed.contains(room.id)) floor.furniture.add(f);
  }
  furnish(floor, only: changed);
  final next = plan.withFloor(floor);
  return next.withFloor(floor, score: rescore(next));
}

String _outline(FloorPlan f, String id) {
  final r = f.room(id)!;
  final gaps = [
    for (final w in f.walls)
      if (w.a == id || w.b == id)
        for (final o in w.openings) '${w.vertical},${w.at},${w.from + o.from},${w.from + o.to}',
  ]..sort();
  return '${r.x},${r.y},${r.w},${r.d}|${gaps.join(';')}';
}

/// Whether every room can still be walked to.
bool allReachable(FloorPlan f) {
  final live = f.rooms.where((r) => r.type == RoomType.living || r.type == RoomType.lounge).firstOrNull;
  if (live == null) return true;
  final reached = {live.id}, queue = [live.id];
  while (queue.isNotEmpty) {
    final at = queue.removeLast(), room = f.room(at)!;
    for (final o in f.rooms) {
      if (reached.contains(o.id)) continue;
      final walls = f.walls.where((w) => (w.a == at && w.b == o.id) || (w.b == at && w.a == o.id));
      final joined = walls.isEmpty ? _touch(room, o) : walls.any((w) => w.openings.any((e) => e.walkable && e.width >= 1.8));
      if (joined) {
        reached.add(o.id);
        queue.add(o.id);
      }
    }
  }
  return f.rooms.every((r) => r.type == RoomType.parking || reached.contains(r.id));
}

bool _touch(Room a, Room b) {
  final x = math.min(a.right, b.right) - math.max(a.x, b.x), y = math.min(a.front, b.front) - math.max(a.y, b.y);
  return (x == 0 && y > 0) || (y == 0 && x > 0);
}

HomePlan _withFurniture(HomePlan plan, int level, List<Furniture> items, [Furniture? added]) {
  final old = plan.floors[level];
  final floor = FloorPlan(level, old.rooms)
    ..walls.addAll(old.walls)
    ..furniture.addAll(items);
  if (added != null) clearPictures(floor, added);
  return plan.withFloor(floor);
}

HomePlan removeFurniture(HomePlan plan, int level, Furniture f) =>
    _withFurniture(plan, level, [for (final o in plan.floors[level].furniture) if (!identical(o, f)) o]);

/// Swaps [f] for [to], which is the same item in a new place.
HomePlan? placeFurniture(HomePlan plan, int level, Furniture f, Furniture to) {
  final floor = plan.floors[level];
  if (!fits(floor, to, instead: f)) return null;
  return _withFurniture(plan, level, [for (final o in floor.furniture) identical(o, f) ? to : o], to);
}

/// Pulls an item flush to a wall that is within reach, and onto a quarter-foot grid.
Furniture snap(FloorPlan floor, Furniture f) {
  final r = roomAt(floor, f.x, f.y);
  if (r == null) return f;
  double axis(double c, double half, double lo, double hi) {
    if ((c - half - lo - .4).abs() < .6 || c - half < lo + .4) return lo + .4 + half;
    if ((hi - .4 - c - half).abs() < .6 || c + half > hi - .4) return hi - .4 - half;
    return (c * 4).roundToDouble() / 4;
  }

  return f.moved(axis(f.x, f.spanX / 2, r.x, r.right), axis(f.y, f.spanY / 2, r.y, r.front));
}

/// Turns an item a quarter, shifting it a little when it no longer fits.
Furniture? turned(FloorPlan floor, Furniture f) {
  for (var q = 1; q < 4; q++) {
    for (final reach in const [0.0, .5, 1.0, 1.5, 2.0, 3.0]) {
      for (var i = 0; i < 8; i++) {
        final a = i * math.pi / 4;
        final to = snap(floor, f.moved(f.x + reach * math.cos(a), f.y + reach * math.sin(a), (f.turn + q) % 4));
        if (fits(floor, to, instead: f)) return to;
        if (reach == 0) break;
      }
    }
  }
  return null;
}

/// What can be added, with sizes in feet.
const catalogue = <(String label, String type, double w, double d)>[
  ('Sofa, 3 seats', 'sofa', 7, 3), ('Sofa, 2 seats', 'sofa', 5, 2.8), ('Armchair', 'armchair', 2.6, 2.6),
  ('Coffee table', 'coffee', 3.4, 1.9), ('TV unit', 'tv', 5, 1.4), ('Dining table', 'dining', 5, 3),
  ('Double bed', 'bed', 6, 6.8), ('Single bed', 'bed', 3.5, 6.4), ('Side table', 'nightstand', 1.4, 1.3),
  ('Wardrobe, large', 'wardrobe', 6, 2), ('Wardrobe, small', 'wardrobe', 3, 2), ('Desk', 'desk', 3.6, 1.8),
  ('Bookshelf', 'bookshelf', 4, 1.1), ('Cabinet', 'cabinet', 3.5, 1.6), ('Fridge', 'fridge', 2.5, 2.3),
  ('Mandir', 'mandir', 2, 1.2), ('Plant', 'plant', 1.4, 1.4),
];

/// Adds an item near [x],[y]'s room. Null when it does not fit there.
(HomePlan, Furniture)? addFurniture(HomePlan plan, int level, Room room, String type, double w, double d) {
  final floor = plan.floors[level], f = findPlace(floor, room, type, w, d);
  return f == null ? null : (_withFurniture(plan, level, [...floor.furniture, f], f), f);
}
