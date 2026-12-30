/// Changes made by hand to a finished plan. Every function returns a new plan
/// and leaves the old one alone, which is what makes undo simple.
library;

import 'dart:math' as math;

import 'design.dart';
import 'furnish.dart';
import 'models.dart';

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
    RoomType.lounge || RoomType.dining => 8,
    RoomType.kitchen || RoomType.study => 6,
    // Room for a car one way or the other.
    RoomType.parking => other >= 14 ? 8.5 : 14,
    RoomType.bath => 4,
    RoomType.dressing || RoomType.pooja => 3.5,
    RoomType.sitout || RoomType.utility || RoomType.passage || RoomType.balcony || RoomType.store || RoomType.stair => 3,
  };
}

/// Slides a wall to [at] feet. Null when a room would lose its door or size.
HomePlan? moveWall(HomePlan plan, int level, WallGrip g, double at) {
  final to = (at * 2).roundToDouble() / 2;
  if (to < g.min || to > g.max) return null;
  if (to == g.at) return plan;
  final old = plan.floors[level], by = to - g.at;
  final rooms = [
    for (final r in old.rooms)
      if (g.before.contains(r.id))
        g.vertical ? r.at(r.x, r.y, r.w + by, r.d) : r.at(r.x, r.y, r.w, r.d + by)
      else if (g.after.contains(r.id))
        g.vertical ? r.at(r.x + by, r.y, r.w - by, r.d) : r.at(r.x, r.y + by, r.w, r.d - by)
      else
        r,
  ];
  // Where a gap lies behind the wall, another room may stand beyond it.
  for (final r in rooms) {
    if (rooms.any((o) => o != r && math.min(o.right, r.right) - math.max(o.x, r.x) > .02 && math.min(o.front, r.front) - math.max(o.y, r.y) > .02)) return null;
  }
  final next = withRooms(plan, level, rooms);
  return allReachable(next.floors[level]) || !allReachable(old) ? next : null;
}

/// Whether every room can still be walked to.
bool allReachable(FloorPlan f) {
  final reached = reachable(f);
  return f.rooms.every((r) => r.type == RoomType.parking || r.type == RoomType.sitout || reached.contains(r.id));
}

/// The rooms one can walk to from the living room, or from the main room of the floor.
Set<String> reachable(FloorPlan f) {
  final live = f.heart ?? f.rooms.where((r) => !r.type.openAir).firstOrNull;
  if (live == null) return const {};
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
  return reached;
}

bool _touch(Room a, Room b) {
  final x = math.min(a.right, b.right) - math.max(a.x, b.x), y = math.min(a.front, b.front) - math.max(a.y, b.y);
  return (x == 0 && y > 0) || (y == 0 && x > 0);
}

HomePlan _withFurniture(HomePlan plan, int level, List<Furniture> items, [Furniture? added]) {
  final old = plan.floors[level];
  final floor = FloorPlan(level, old.rooms, rules: old.rules)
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
  if (!(f.hangs ? _hangsFree(floor, to, f) : fits(floor, to, instead: f, loose: true))) return null;
  return _withFurniture(plan, level, [for (final o in floor.furniture) identical(o, f) ? to : o], to);
}

/// Pulls an item flush to a wall that is within reach, and onto a quarter-foot grid.
Furniture snap(FloorPlan floor, Furniture f) {
  final r = roomAt(floor, f.x, f.y);
  if (r == null) return f;
  if (f.hangs) {
    // To the nearest wall, facing the room.
    final gaps = [f.y - r.y, f.x - r.x, r.front - f.y, r.right - f.x];
    final t = [0, 1, 2, 3].reduce((a, b) => gaps[b] < gaps[a] ? b : a), half = f.w / 2 + .3;
    double along(double v, double lo, double hi) => hi - lo < 2 * half ? (lo + hi) / 2 : ((v * 4).roundToDouble() / 4).clamp(lo + half, hi - half).toDouble();
    return switch (t) {
      0 => f.moved(along(f.x, r.x, r.right), r.y + .3, 0),
      2 => f.moved(along(f.x, r.x, r.right), r.front - .3, 2),
      1 => f.moved(r.x + .3, along(f.y, r.y, r.front), 1),
      _ => f.moved(r.right - .3, along(f.y, r.y, r.front), 3),
    };
  }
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
        if (fits(floor, to, instead: f, loose: true)) return to;
        if (reach == 0) break;
      }
    }
  }
  return null;
}

/// What can be added, by group, with sizes in feet.
const furnitureGroups = <(String, List<(String label, String type, double w, double d)>)>[
  ('Living', [
    ('Sofa, 3 seats', 'sofa', 7, 3), ('Sofa, 2 seats', 'sofa', 5, 2.8), ('Corner sofa (L shape)', 'lsofa', 8, 6), ('Recliner', 'recliner', 3, 3.2),
    ('Armchair', 'armchair', 2.6, 2.6), ('Diwan', 'diwan', 6, 2.6), ('Jhoola (swing)', 'swing', 4.6, 2.6), ('Bean bag', 'beanbag', 2.8, 2.8), ('Pouffe', 'pouffe', 1.7, 1.7),
    ('Coffee table', 'coffee', 3.4, 1.9), ('TV unit', 'tv', 5, 1.4), ('Console with mirror', 'console', 3.5, 1.1), ('Shoe rack', 'shoerack', 3, 1.1),
    ('Aquarium', 'aquarium', 3, 1.3), ('Jaali partition', 'jaali', 4, .3), ('Carpet, large', 'rug', 8, 5.5), ('Carpet, small', 'rug', 5, 3), ('Floor lamp', 'floorlamp', 1.3, 1.3),
  ]),
  ('Bedroom', [
    ('King bed', 'bed', 6, 6.8), ('Queen bed', 'bed', 5, 6.8), ('Single bed', 'bed', 3.5, 6.4), ('Bunk bed', 'bunk', 3.6, 6.7), ('Baby cot', 'cot', 2.5, 4.4), ('Charpai', 'charpai', 3, 6),
    ('Side table', 'nightstand', 1.4, 1.3), ('Wardrobe, large', 'wardrobe', 6, 2), ('Wardrobe, small', 'wardrobe', 3, 2),
    ('Dressing table', 'dresser', 3.2, 1.5), ('Chest of drawers', 'drawers', 3.2, 1.6),
  ]),
  ('Kitchen and dining', [
    ('Dining table, 4 seats', 'dining', 5, 3), ('Dining table, 6 seats', 'dining', 6.6, 3.2), ('Dining table, 8 seats', 'dining', 8.6, 3.4), ('Round dining table', 'roundtable', 5, 5),
    ('Kitchen counter', 'counter', 7, 2), ('Kitchen island', 'island', 5, 2.6), ('Bar stool', 'stool', 1.4, 1.4), ('Dining chair', 'chair', 1.5, 1.6), ('Fridge', 'fridge', 2.5, 2.3),
    ('Crockery unit', 'crockery', 4, 1.4), ('Cabinet', 'cabinet', 3.5, 1.6), ('Gas cylinder', 'cylinder', 1.1, 1.1), ('Water purifier', 'purifier', 1, .12),
  ]),
  ('Bathroom and utility', [
    ('Toilet', 'wc', 1.6, 2.2), ('Wash basin', 'basin', 2, 1.5), ('Shower', 'shower', 3, 3), ('Bathtub', 'bathtub', 2.6, 5.4), ('Geyser', 'geyser', 1.5, .12),
    ('Washing machine', 'washer', 2, 2), ('Sink', 'sink', 2, 1.7), ('Inverter and battery', 'inverter', 1.8, 1.2),
  ]),
  ('Study and fitness', [
    ('Desk', 'desk', 3.6, 1.8), ('Office chair', 'officechair', 2.2, 2.2), ('Bookshelf', 'bookshelf', 4, 1.1), ('Treadmill', 'treadmill', 2.8, 5.8),
  ]),
  ('Pooja', [('Mandir', 'mandir', 2, 1.2), ('Mandir, large', 'mandir', 3, 1.6), ('Tulsi stand', 'tulsi', 1.8, 1.8)]),
  ('On the wall', [
    ('Picture', 'art', 2.5, .12), ('Air conditioner', 'ac', 3, .12), ('Long mirror', 'mirror', 1.8, .12), ('Wall clock', 'clock', 1.2, .12), ('Wall shelves', 'wallshelf', 3, .12),
  ]),
  ('Plants and outdoor', [
    ('Plant, large', 'plant', 1.4, 1.4), ('Plant, small', 'plant', 1.1, 1.1), ('Bench', 'bench', 4, 1.5), ('Garden table', 'patio', 5.5, 5.5), ('Air cooler', 'cooler', 2, 1.8),
    ('Car', 'car', 5.8, 13), ('Scooter', 'scooter', 2.2, 6), ('Bicycle', 'bicycle', 1.8, 5.6),
  ]),
];

final catalogue = [for (final (_, items) in furnitureGroups) ...items];

/// Adds an item to a room, at [at] when it is free there. Null when the room is full.
(HomePlan, Furniture)? addFurniture(HomePlan plan, int level, Room room, String type, double w, double d, {(double, double)? at, String? photo, double? h, String? color}) {
  final floor = plan.floors[level];
  Furniture dress(Furniture f) => Furniture(type, f.x, f.y, w, d, f.turn, photo: photo, h: h, color: color);
  Furniture? f;
  if (Furniture.onWalls.contains(type)) {
    f = _hang(floor, room, type, w);
  } else {
    if (at case (final x, final y)) {
      for (final t in const [0, 1]) {
        final here = snap(floor, Furniture(type, x, y, w, d, t));
        if (fits(floor, here, loose: true)) {
          f = here;
          break;
        }
      }
    }
    f ??= findPlace(floor, room, type, w, d);
  }
  if (f == null) return null;
  final item = dress(f);
  return (_withFurniture(plan, level, [...floor.furniture, item], item), item);
}

/// A free stretch of wall for something that hangs.
Furniture? _hang(FloorPlan floor, Room r, String type, double w) {
  for (var s = 0.0; s < math.max(r.w, r.d); s += .5) {
    for (final f in [
      if (s < r.w) ...[Furniture(type, r.x + s, r.y + .3, w, .12, 0), Furniture(type, r.x + s, r.front - .3, w, .12, 2)],
      if (s < r.d) ...[Furniture(type, r.x + .3, r.y + s, w, .12, 1), Furniture(type, r.right - .3, r.y + s, w, .12, 3)],
    ]) {
      if (_hangsFree(floor, f) && !floor.furniture.any((o) => !o.clear && (o.x - f.x).abs() < (o.spanX + f.spanX) / 2 + .2 && (o.y - f.y).abs() < (o.spanY + f.spanY) / 2 + .2)) return f;
    }
  }
  // Above the furniture when no wall is bare.
  for (var s = 0.0; type != 'mirror' && s < math.max(r.w, r.d); s += .5) {
    for (final f in [
      if (s < r.w) ...[Furniture(type, r.x + s, r.y + .3, w, .12, 0), Furniture(type, r.x + s, r.front - .3, w, .12, 2)],
      if (s < r.d) ...[Furniture(type, r.x + .3, r.y + s, w, .12, 1), Furniture(type, r.right - .3, r.y + s, w, .12, 3)],
    ]) {
      if (_hangsFree(floor, f) && !_behindTall(floor, f)) return f;
    }
  }
  return null;
}

bool _hangsFree(FloorPlan floor, Furniture f, [Furniture? instead]) =>
    onWall(floor, f) &&
    !floor.furniture.any((o) => o.hangs && !identical(o, instead) && (o.x - f.x).abs() < (o.spanX + f.spanX) / 2 && (o.y - f.y).abs() < (o.spanY + f.spanY) / 2);

bool _behindTall(FloorPlan floor, Furniture f) {
  final bare = FloorPlan(0, floor.rooms)..furniture.add(Furniture('art', f.x, f.y, f.w, f.d, f.turn));
  for (final o in floor.furniture) {
    if (!o.hangs) clearPictures(bare, o);
  }
  return bare.furniture.isEmpty;
}

/// Swaps an item for one that differs only in looks or size.
HomePlan? changeFurniture(HomePlan plan, int level, Furniture f, Furniture to) =>
    to.w <= f.w && to.d <= f.d ? _withFurniture(plan, level, [for (final o in plan.floors[level].furniture) identical(o, f) ? to : o]) : placeFurniture(plan, level, f, to);

/// Lays the furniture of a room out again, each time in another way if there is one.
HomePlan? rearrange(HomePlan plan, int level, String id) {
  final old = plan.floors[level], room = old.room(id);
  if (room == null) return null;
  bool here(Furniture f) => roomAt(old, f.x, f.y)?.id == id;
  String shape(Iterable<Furniture> all) => ([for (final f in all) if (!f.clear && f.photo == null) '${f.type}${f.x.toStringAsFixed(1)},${f.y.toStringAsFixed(1)},${f.turn}']..sort()).join(';');
  final now = shape(old.furniture.where(here));
  // Goes on from the arrangement shown now, so that every one comes by.
  final seen = <String>[], made = <List<Furniture>>[];
  for (var v = 0; v < 5; v++) {
    final floor = FloorPlan(level, old.rooms, rules: old.rules)
      ..walls.addAll(old.walls)
      ..furniture.addAll([for (final f in old.furniture) if (!here(f)) f]);
    furnish(floor, only: {id}, variant: v);
    final key = shape(floor.furniture.where(here));
    if (seen.contains(key)) continue;
    seen.add(key);
    made.add([...floor.furniture]);
  }
  final at = seen.indexOf(now);
  if (made.isEmpty || seen.length == 1 && at == 0) return null;
  var next = _withFurniture(plan, level, made[(at + 1) % made.length]);
  // The owner's own pieces come back where there is space.
  for (final f in old.furniture.where((f) => here(f) && f.photo != null)) {
    next = addFurniture(next, level, room, f.type, f.w, f.d, at: (f.x, f.y), photo: f.photo, h: f.h, color: f.color)?.$1 ?? next;
  }
  return next;
}

/// Takes everything out of a room.
HomePlan clearRoom(HomePlan plan, int level, String id) =>
    _withFurniture(plan, level, [for (final f in plan.floors[level].furniture) if (roomAt(plan.floors[level], f.x, f.y)?.id != id) f]);
