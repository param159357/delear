/// Everything the owner can do to a home by hand: rooms, walls, doors, windows,
/// floors and finishes. Each function returns a new plan and leaves the old one
/// alone, or returns null when the change is not possible.
library;

import 'dart:math' as math;

import 'edit.dart' show allReachable, reachable;
import 'furnish.dart';
import 'generator.dart';
import 'models.dart';
import 'plot.dart';
import 'walls.dart';

/// Smallest room anyone may draw, in feet.
const minSide = 3.0;

double half(double v) => (v * 2).roundToDouble() / 2;

/// A property with nothing on it yet.
HomePlan emptyPlan(Brief brief) => HomePlan(brief, [FloorPlan(0, [])], const Score(space: 0, light: 0, flow: 0, vastu: 0, total: 0), 'My own design',
    bx: 0, by: 0, bw: brief.width, bd: brief.depth, carInYard: false);

bool _edge(double a, double b) => (a - b).abs() < .01;

/// Lays [rooms] out on a floor. Doors, windows and furniture stay as they were
/// wherever they still can; rooms in [fresh] get new ones.
///
/// Rooms in [renew] also let go of the doors and windows they had.
HomePlan withRooms(HomePlan plan, int level, List<Room> rooms, {Map<String, bool>? rules, Set<String> fresh = const {}, Set<String> renew = const {}}) {
  final old = plan.floors[level], b = plan.brief;
  rooms = [for (final r in rooms) _exact(r)];
  final ids = {for (final r in rooms) r.id};
  final floor = FloorPlan(level, rooms, rules: {
    for (final e in (rules ?? old.rules).entries)
      if (e.key.split('|').every((id) => id.isEmpty || ids.contains(id))) e.key: e.value,
  });
  traceWalls(floor);

  // Whatever led into a room, or lit it, before the change.
  Set<String> having(FloorPlan f, bool Function(Opening) test) =>
      {for (final w in f.walls) if (w.openings.any(test)) ...[?w.a, ?w.b]};
  Set<String> joined(FloorPlan f) => {for (final e in openEdges(f)) if (e.a != null && e.b != null && e.length >= 2.5) ...[e.a!, e.b!]};
  final doors = having(old, (o) => o.walkable)..addAll(joined(old)), windows = having(old, (o) => !o.walkable);
  final entered = old.walls.any((w) => w.openings.any((o) => o.kind == OpeningKind.entrance));

  for (final w in old.walls) {
    if (renew.contains(w.a) || renew.contains(w.b)) continue;
    for (final o in w.openings) {
      _carry(floor, w, o);
    }
  }
  final stillDoors = having(floor, (o) => o.walkable)..addAll(joined(floor)), stillWindows = having(floor, (o) => !o.walkable);
  final live = floor.heart;
  final noEntrance = !floor.walls.any((w) => w.openings.any((o) => o.kind == OpeningKind.entrance));
  addDoors(floor, flat: b.isFlat, only: {
    for (final r in rooms)
      if (fresh.contains(r.id) || doors.contains(r.id) && !stillDoors.contains(r.id)) r.id,
    if (live != null && level == 0 && noEntrance && (entered || fresh.isNotEmpty)) live.id,
  });
  // Rooms cut off by the change get a way back in, one at a time.
  final before = reachable(old);
  for (final tried = <String>{}; ; ) {
    final now = reachable(floor);
    final lost = floor.rooms.where((r) => before.contains(r.id) && !now.contains(r.id) && !tried.contains(r.id)).toList();
    if (lost.isEmpty) break;
    final r = lost.where((r) => floor.walls.any((w) => w.a == r.id && now.contains(w.b) || w.b == r.id && now.contains(w.a))).firstOrNull ?? lost.first;
    tried.add(r.id);
    addDoors(floor, flat: b.isFlat, only: {r.id});
  }
  addWindows(floor, b, only: {
    for (final r in rooms)
      if (fresh.contains(r.id) || windows.contains(r.id) && !stillWindows.contains(r.id)) r.id,
  });

  _carryFurniture(old, floor, fresh);
  return boxed(plan.withFloor(floor));
}

/// Puts an opening into the wall that now stands between the same two rooms.
void _carry(FloorPlan floor, Wall was, Opening o) {
  final key = FloorPlan.pairKey(was.a, was.b), from = was.from + o.from;
  Wall? best;
  var gap = double.infinity;
  for (final w in floor.walls) {
    if (w.vertical != was.vertical || w.kind == WallKind.rail || FloorPlan.pairKey(w.a, w.b) != key) continue;
    // An outer wall can appear on the far side of the same room: keep to our side.
    if ((w.a == null) != (was.a == null)) continue;
    final off = (w.at - was.at).abs() + math.max(0.0, math.max(w.from - from, from + o.width - w.to));
    if (off < gap) {
      gap = off;
      best = w;
    }
  }
  if (best == null) return;
  final w = best, room = w.length - .6;
  final size = math.min(o.width, room);
  if (size < math.min(o.width, o.walkable ? 2.0 : 1.5)) return;
  final start = (_edge(w.length, was.length) ? o.from : from - w.from).clamp(.3, math.max(.3, w.length - .3 - size)).toDouble();
  final spot = freeSpot(w, size, start);
  if (spot == null) return;
  w.openings
    ..add(o.at(spot, spot + size))
    ..sort((a, b) => a.from.compareTo(b.from));
}

/// The place nearest to [wish] where an opening of this [size] fits in a wall.
double? freeSpot(Wall w, double size, double wish, {Opening? instead}) {
  double? best;
  bool free(double s) => s >= .29 && s + size <= w.length - .29 && w.openings.every((o) => instead != null && sameOpening(o, instead) || s + size + .2 <= o.from || s >= o.to + .2);
  if (free(wish)) return wish;
  for (var s = .3; s + size <= w.length - .29; s += .25) {
    if (free(s) && (best == null || (s - wish).abs() < (best - wish).abs())) best = s;
  }
  return best;
}

void _carryFurniture(FloorPlan old, FloorPlan floor, Set<String> fresh) {
  for (final f in old.furniture) {
    final was = roomAt(old, f.x, f.y), now = floor.room(was?.id);
    if (was == null || now == null || fresh.contains(now.id)) continue;
    // Things stay beside the wall they stood against.
    double shift(double c, double lo0, double hi0, double lo1, double hi1) => (c - lo0) <= (hi0 - c) ? c + lo1 - lo0 : c + hi1 - hi0;
    final to = _edge(was.w, now.w) && _edge(was.d, now.d)
        ? f.moved(f.x + now.x - was.x, f.y + now.y - was.y)
        : f.moved(shift(f.x, was.x, was.right, now.x, now.right), shift(f.y, was.y, was.front, now.y, now.front));
    final same = _edge(was.x, now.x) && _edge(was.y, now.y) && _edge(was.w, now.w) && _edge(was.d, now.d);
    if (f.hangs ? same || onWall(floor, to) : same && fits(floor, f, loose: true) || fits(floor, to, loose: true)) {
      floor.furniture.add(same ? f : to);
    } else if (!f.hangs) {
      final again = findPlace(floor, now, f.type, f.w, f.d);
      if (again != null) floor.furniture.add(f.moved(again.x, again.y, again.turn));
    }
  }
  furnish(floor, only: {for (final r in floor.rooms) if (fresh.contains(r.id)) r.id});
}

/// Whether a picture still hangs on a solid stretch of wall.
bool onWall(FloorPlan floor, Furniture f) => floor.walls.any((w) {
      if (w.vertical == f.turn.isEven || w.kind == WallKind.rail) return false;
      final along = (w.vertical ? f.y : f.x) - w.from, off = ((w.vertical ? f.x : f.y) - w.at).abs();
      return off < .6 && along - f.w / 2 >= 0 && along + f.w / 2 <= w.length && w.openings.every((o) => along + f.w / 2 <= o.from || along - f.w / 2 >= o.to);
    });

/// Fits the building outline to the rooms, and scores the result.
HomePlan boxed(HomePlan p) {
  final all = [for (final f in p.floors) ...f.rooms];
  if (all.isEmpty) return emptyPlan(p.brief);
  final x0 = all.map((r) => r.x).reduce(math.min), y0 = all.map((r) => r.y).reduce(math.min);
  final x1 = all.map((r) => r.right).reduce(math.max), y1 = all.map((r) => r.front).reduce(math.max);
  int count(RoomType t) => all.where((r) => r.type == t).length;
  final brief = p.brief.copyWith(
      floors: p.floors.length, bedrooms: count(RoomType.bedroom), bathrooms: count(RoomType.bath), parking: p.brief.parking && (count(RoomType.parking) > 0 || p.carInYard));
  final next = HomePlan(brief, p.floors, p.score, p.title, bx: x0, by: y0, bw: x1 - x0, bd: y1 - y0, carInYard: p.carInYard && (brief.outline == null ? p.brief.depth - y1 >= 14 : carSpot(brief, p.floors.first.rooms) != null));
  return HomePlan(brief, p.floors, rescore(next), p.title, bx: x0, by: y0, bw: x1 - x0, bd: y1 - y0, carInYard: next.carInYard);
}

// ---- Rooms ----

/// Starting sizes for new rooms, in feet.
const roomSizes = <RoomType, (double, double)>{
  RoomType.living: (15, 13), RoomType.dining: (11, 10), RoomType.kitchen: (10, 8), RoomType.bedroom: (12, 12), RoomType.bath: (5, 8),
  RoomType.pooja: (5, 5), RoomType.passage: (4, 10), RoomType.stair: (7, 11), RoomType.balcony: (10, 4), RoomType.sitout: (10, 5),
  RoomType.parking: (10, 16), RoomType.utility: (5, 6), RoomType.study: (10, 9), RoomType.lounge: (12, 11), RoomType.dressing: (6, 6), RoomType.store: (6, 5),
};

bool inPlot(Brief b, Room r) => plotHolds(b, r.x, r.y, r.w, r.d);

/// A place for a room of this size that touches the others, or null.
Room? _place(HomePlan plan, int level, Room r) {
  final b = plan.brief, rooms = plan.floors[level].rooms, below = level == 0 ? const <Room>[] : plan.floors[level - 1].rooms;
  if (r.w > b.width || r.d > b.depth) return null;
  final near = rooms.isEmpty ? below : rooms;
  final xs = {half((b.width - r.w) / 2), 0.0, b.width - r.w, if (b.outline != null) for (var x = 1.0; x + r.w < b.width; x += 2) x, for (final o in near) ...[o.x - r.w, o.x, o.right - r.w, o.right]};
  final ys = {b.isFlat ? 0.0 : half((b.depth - r.d) * .7), 0.0, b.depth - r.d, if (b.outline != null) for (var y = 1.0; y + r.d < b.depth; y += 2) y, for (final o in near) ...[o.y - r.d, o.y, o.front - r.d, o.front]};
  Room? best;
  var most = double.negativeInfinity;
  for (final x in xs) {
    for (final y in ys) {
      final t = r.at(x, y);
      if (!inPlot(b, t) || rooms.any(t.overlaps)) continue;
      // Long shared walls make compact homes; upper rooms need support.
      var worth = -((t.cx - b.width / 2).abs() + (t.cy - b.depth / 2).abs()) * .15;
      for (final o in rooms) {
        final x = math.min(o.right, t.right) - math.max(o.x, t.x), y = math.min(o.front, t.front) - math.max(o.y, t.y);
        if (x >= 0 && y >= 0) worth += x + y;
      }
      // Rooms belong within reach of the living room or lobby.
      final heart = plan.floors[level].heart;
      if (heart != null && !r.type.openAir) {
        final x = math.min(heart.right, t.right) - math.max(heart.x, t.x), y = math.min(heart.front, t.front) - math.max(heart.y, t.y);
        if (x >= 4 && y >= 0 || y >= 4 && x >= 0) worth += 10;
      }
      // Nothing shuts the living room off from the road.
      final live = level == 0 && r.type != RoomType.sitout ? plan.floors.first.ofType(RoomType.living) : null;
      if (live != null && t.y >= live.front - .01 && t.x < live.right && t.right > live.x) worth -= 60;
      if (below.isNotEmpty) worth += supported(below, t) * 40;
      if (worth > most) {
        most = worth;
        best = t;
      }
    }
  }
  return best;
}

/// How much of a room stands on rooms below it, 0 to 1.
double supported(List<Room> below, Room r) =>
    below.fold(0.0, (s, o) => s + math.max(0, math.min(o.right, r.right) - math.max(o.x, r.x)) * math.max(0, math.min(o.front, r.front) - math.max(o.y, r.y))) / r.area;

String _freshId(HomePlan plan) {
  final used = {for (final f in plan.floors) for (final r in f.rooms) r.id};
  for (var i = 1;; i++) {
    if (!used.contains('own$i')) return 'own$i';
  }
}

String _nameFor(List<Room> rooms, RoomType t) {
  final n = rooms.where((r) => r.type == t).length;
  return n == 0 ? t.label : '${t.label} ${n + 1}';
}

/// Adds a room, a little smaller than usual when space is short.
(HomePlan, String)? addRoom(HomePlan plan, int level, RoomType type) {
  final (w0, d0) = roomSizes[type]!;
  final id = _freshId(plan), rooms = plan.floors[level].rooms;
  if (type == RoomType.stair && plan.floors.any((f) => f.ofType(RoomType.stair) != null)) return null;
  for (final k in const [1.0, .85, .7]) {
    for (final (w, d) in {(half(w0 * k), half(d0 * k)), (half(d0 * k), half(w0 * k))}) {
      final r = _place(plan, level, Room(id, type, 0, 0, w, d, name: _nameFor(rooms, type)));
      final next = r == null ? null : _apply(plan, level, r, fresh: true);
      if (next != null) return (next, id);
    }
  }
  return null;
}

/// Replaces or adds one room. Stairs go up through every floor, so they change on all.
HomePlan? _apply(HomePlan plan, int level, Room to, {bool fresh = false}) {
  to = _exact(to);
  if (!inPlot(plan.brief, to) || to.w < minSide || to.d < minSide) return null;
  final stairs = to.type == RoomType.stair;
  var next = plan;
  for (final f in plan.floors) {
    if (f.level != level && !stairs) continue;
    final was = f.level == level ? f.room(to.id) : f.ofType(RoomType.stair);
    final now = f.level == level ? to : Room(was?.id ?? _freshId(next), RoomType.stair, to.x, to.y, to.w, to.d, name: to.name, side: to.side);
    if (f.rooms.any((o) => o.id != was?.id && _exact(o).overlaps(now))) return null;
    next = withRooms(next, f.level, [
      for (final r in f.rooms) r.id == was?.id ? now : r,
      if (was == null) now,
    ], fresh: {if (fresh || was == null) now.id});
  }
  return next;
}

/// Two rooms trade places, each taking the other's size.
HomePlan? swapRooms(HomePlan plan, int level, String one, String two) {
  final f = plan.floors[level], a = f.room(one), b = f.room(two);
  if (a == null || b == null || one == two || a.type == RoomType.stair || b.type == RoomType.stair) return null;
  Room put(Room r, Room where) => r.change(free: true).at(where.x, where.y, where.w, where.d);
  return withRooms(
      plan, level, [
        for (final r in f.rooms) r.id == one ? put(a, b) : r.id == two ? put(b, a) : r.owner == one || r.owner == two ? r.change(free: true) : r,
      ],
      rules: {for (final e in f.rules.entries) if (!e.key.split('|').any({one, two}.contains)) e.key: e.value}, fresh: {one, two}, renew: {one, two});
}

/// Edges are kept to 1/128 of a foot, which adds up without rounding errors.
double exact(double v) => (v * 128).roundToDouble() / 128;

Room _exact(Room r) {
  final x = exact(r.x), y = exact(r.y), w = exact(r.right) - x, d = exact(r.front) - y;
  return x == r.x && y == r.y && w == r.w && d == r.d ? r : r.at(x, y, w, d);
}

/// Pulls one dragged edge to a line other rooms share, else to half feet.
double snapEdge(HomePlan plan, int level, String id, bool vertical, double at) {
  final b = plan.brief;
  var best = half(at), gap = .8;
  for (final e in [
    0.0, vertical ? b.width : b.depth,
    for (final o in [...plan.floors[level].rooms, if (level > 0) ...plan.floors[level - 1].rooms])
      if (o.id != id) ...vertical ? [o.x, o.right] : [o.y, o.front],
  ]) {
    if ((e - at).abs() < gap) {
      gap = (e - at).abs();
      best = e;
    }
  }
  return best;
}

/// Pulls a dragged room flush to its neighbours and the plot, else to half feet.
Room snapRoom(HomePlan plan, int level, Room r, {double reach = 1}) {
  final b = plan.brief, others = [for (final o in plan.floors[level].rooms) if (o.id != r.id) o, if (level > 0) ...plan.floors[level - 1].rooms];
  double pull(double at, double size, Iterable<double> edges, double max) {
    var best = half(at), gap = reach;
    for (final e in edges) {
      for (final to in [e, e - size]) {
        if ((to - at).abs() < gap) {
          gap = (to - at).abs();
          best = to;
        }
      }
    }
    return best.clamp(0, math.max(0, max - size)).toDouble();
  }

  return r.at(pull(r.x, r.w, [0, b.width, for (final o in others) ...[o.x, o.right]], b.width),
      pull(r.y, r.d, [0, b.depth, for (final o in others) ...[o.y, o.front]], b.depth));
}

/// Puts a room somewhere else. Null when it would lie over another.
HomePlan? moveRoom(HomePlan plan, int level, String id, double x, double y) {
  final r = plan.floors[level].room(id);
  return r == null ? null : _apply(plan, level, r.at(x, y));
}

/// Gives a room a new outline. Rooms in the way give up space, unless they
/// would become too small. Null when that fails.
HomePlan? resizeRoom(HomePlan plan, int level, String id, double x, double y, double w, double d) {
  final f = plan.floors[level], r = f.room(id);
  if (r == null || w < minSide || d < minSide) return null;
  final to = _exact(r.at(x, y, w, d));
  if (!inPlot(plan.brief, to)) return null;
  if (r.type == RoomType.stair) return _apply(plan, level, to);
  final rooms = <Room>[];
  for (final o in f.rooms.map(_exact)) {
    if (o.id == id) {
      rooms.add(to);
    } else if (!o.overlaps(to)) {
      rooms.add(o);
    } else {
      final cut = o.type == RoomType.stair ? null : _cut(o, _exact(r), to);
      if (cut == null) return null;
      rooms.add(cut);
    }
  }
  return withRooms(plan, level, rooms);
}

/// [o] with the side facing [was] pushed back to the edge of [to].
Room? _cut(Room o, Room was, Room to) {
  final Room c;
  if (o.x >= was.right - .01) {
    c = o.at(to.right, o.y, o.right - to.right, o.d);
  } else if (o.right <= was.x + .01) {
    c = o.at(o.x, o.y, to.x - o.x, o.d);
  } else if (o.y >= was.front - .01) {
    c = o.at(o.x, to.front, o.w, o.front - to.front);
  } else if (o.front <= was.y + .01) {
    c = o.at(o.x, o.y, o.w, to.y - o.y);
  } else {
    return null;
  }
  return c.w < minSide || c.d < minSide ? null : c;
}

HomePlan removeRoom(HomePlan plan, int level, String id) {
  final stairs = plan.floors[level].room(id)?.type == RoomType.stair;
  var next = plan;
  for (final f in plan.floors) {
    if (f.level != level && !stairs) continue;
    next = withRooms(next, f.level, [
      for (final r in f.rooms)
        if (stairs ? r.type != RoomType.stair : r.id != id) r.owner == id ? r.change(free: true) : r,
    ]);
  }
  return next;
}

/// Puts a wall across the middle of a room, making a second one of the same kind.
(HomePlan, String)? splitRoom(HomePlan plan, int level, String id, {bool? across}) {
  final f = plan.floors[level], r = f.room(id);
  if (r == null || r.type == RoomType.stair) return null;
  final wide = across ?? r.w >= r.d, cut = half((wide ? r.w : r.d) / 2), other = _freshId(plan);
  if (cut < minSide || (wide ? r.w : r.d) - cut < minSide) return null;
  final a = wide ? r.at(r.x, r.y, cut, r.d) : r.at(r.x, r.y, r.w, cut);
  final type = r.type == RoomType.living ? RoomType.dining : r.type;
  final b = Room(other, type, wide ? r.x + cut : r.x, wide ? r.y : r.y + cut, wide ? r.w - cut : r.w, wide ? r.d : r.d - cut,
      name: _nameFor(f.rooms, type), walls: r.walls, floor: r.floor, ceiling: r.ceiling);
  return (
    withRooms(plan, level, [for (final o in f.rooms) o.id == id ? a : o, b],
        rules: {...f.rules, FloorPlan.pairKey(id, other): true}, fresh: {other}),
    other
  );
}

/// Makes a new room out of one end of a larger room, for a floor without free
/// space. The larger room keeps most of its size. Null when none can give.
(HomePlan, String, Room from)? carveRoom(HomePlan plan, int level, RoomType type) {
  final least = switch (type) {
    RoomType.bedroom => 9.5,
    RoomType.study || RoomType.dining || RoomType.lounge || RoomType.kitchen => 7.5,
    RoomType.bath || RoomType.dressing => 5.0,
    RoomType.pooja || RoomType.store || RoomType.utility => 4.0,
    _ => null,
  };
  if (least == null) return null;
  final f = plan.floors[level];
  (HomePlan, String, Room)? best;
  var most = 0.0;
  for (final r in f.rooms) {
    final keep = switch (r.type) { RoomType.living || RoomType.lounge || RoomType.dining => 9.0, RoomType.bedroom => 9.5, _ => null };
    if (keep == null || r.type == type) continue;
    for (final wide in [true, false]) {
      final long = wide ? r.w : r.d, deep = wide ? r.d : r.w;
      if (long - least < keep || deep < least || least * deep > r.area * .5) continue;
      for (final end in [true, false]) {
        final id = _freshId(plan), at = end ? long - least : 0.0, stay = end ? 0.0 : least;
        final part = Room(id, type, wide ? r.x + at : r.x, wide ? r.y : r.y + at, wide ? least : r.w, wide ? r.d : least, name: _nameFor(f.rooms, type));
        final rest = wide ? r.at(r.x + stay, r.y, r.w - least, r.d) : r.at(r.x, r.y + stay, r.w, r.d - least);
        final next = withRooms(plan, level, [for (final o in f.rooms) o.id == r.id ? rest : o, part],
            rules: {...f.rules, FloorPlan.pairKey(r.id, id): true}, fresh: {id});
        if (!allReachable(next.floors[level])) continue;
        // Best is a new room of good shape that leaves the most behind.
        final worth = rest.area / r.area + math.min(least, deep) / math.max(least, deep) + (r.type == RoomType.bedroom ? -.5 : 0);
        if (worth > most) (best, most) = ((next, id, r), worth);
      }
    }
  }
  return best;
}

/// Turns a room into another kind, with fitting doors, windows and furniture.
HomePlan? retypeRoom(HomePlan plan, int level, String id, RoomType type) {
  final f = plan.floors[level], r = f.room(id);
  if (r == null || r.type == type) return plan;
  if (r.type == RoomType.stair || type == RoomType.stair) return null;
  return withRooms(plan, level, [
    for (final o in f.rooms) o.id == id ? o.change(type: type, name: _nameFor(f.rooms, type), free: true) : o,
  ], fresh: {id});
}

HomePlan renameRoom(HomePlan plan, int level, String id, String name) => _dress(plan, (l, r) => l == level && r.id == id, (r) => r.change(name: name));

/// Covers walls or floor of a room, or of every indoor room. Null brings the style's own back.
HomePlan coverRoom(HomePlan plan, int level, String id, {required bool walls, Surface? surface, bool everywhere = false}) => _dress(
    plan,
    (l, r) => l == level && r.id == id || everywhere && !r.type.openAir && r.type != RoomType.bath,
    (r) => walls ? r.change(walls: surface, plainWalls: surface == null) : r.change(floor: surface, plainFloor: surface == null));

/// Changes how rooms look, which moves nothing.
/// Gives one room, or every room, another ceiling. Null brings the usual one back.
HomePlan ceilRoom(HomePlan plan, int level, String id, String? ceiling, {bool everywhere = false}) => _dress(
    plan, (l, r) => everywhere || l == level && r.id == id, (r) => r.change(ceiling: ceiling, plainCeiling: ceiling == null));

HomePlan _dress(HomePlan plan, bool Function(int level, Room) which, Room Function(Room) change) => HomePlan(
    plan.brief,
    [
      for (final f in plan.floors)
        FloorPlan(f.level, [for (final r in f.rooms) which(f.level, r) ? change(r) : r], rules: f.rules)
          ..walls.addAll(f.walls)
          ..furniture.addAll(f.furniture),
    ],
    plan.score, plan.title,
    bx: plan.bx, by: plan.by, bw: plan.bw, bd: plan.bd, carInYard: plan.carInYard);

// ---- Walls, doors and windows ----

/// Takes the wall between two rooms out, or puts one up.
HomePlan setWall(HomePlan plan, int level, String? a, String? b, bool standing) {
  final f = plan.floors[level];
  return withRooms(plan, level, f.rooms, rules: {...f.rules, FloorPlan.pairKey(a, b): standing});
}

bool sameWall(Wall a, Wall b) => a.vertical == b.vertical && _edge(a.at, b.at) && _edge(a.from, b.from);
bool sameOpening(Opening a, Opening b) => a.kind == b.kind && _edge(a.from, b.from) && _edge(a.to, b.to);

FloorPlan _sameFloor(FloorPlan f, Wall wall, List<Opening> openings) {
  final next = FloorPlan(f.level, f.rooms, rules: f.rules);
  for (final w in f.walls) {
    sameWall(w, wall)
        ? next.walls.add(Wall(w.vertical, w.at, w.from, w.to, w.kind, w.a, w.b)..openings.addAll([...openings]..sort((a, b) => a.from.compareTo(b.from))))
        : next.walls.add(w);
  }
  next.furniture.addAll([for (final i in f.furniture) if (!i.hangs || onWall(next, i)) i]);
  return next;
}

/// Swaps an opening for another, or takes it out when [to] is null.
HomePlan? changeOpening(HomePlan plan, int level, Wall wall, Opening o, Opening? to) {
  if (to != null) {
    final size = to.width.clamp(1.5, math.max(1.5, wall.length - .6)).toDouble();
    if (size > wall.length - .59) return null;
    final s = freeSpot(wall, size, to.from, instead: o);
    if (s == null) return null;
    to = Opening(to.kind, s, s + size, to.sill.clamp(0, 7.5).toDouble(), to.head.clamp(to.sill + 1, 9).toDouble());
  }
  final f = _sameFloor(plan.floors[level], wall, [for (final e in wall.openings) if (!sameOpening(e, o)) e, ?to]);
  return plan.withFloor(f);
}

/// Cuts a door or window at [wish] feet along a wall. Only one front door exists.
(HomePlan, Opening)? addOpening(HomePlan plan, int level, Wall wall, OpeningKind kind, double wish) {
  if (wall.kind == WallKind.rail) return null;
  final (want, sill, head) = switch (kind) {
    OpeningKind.window => (4.0, 2.5, 7.0),
    OpeningKind.slider => (6.0, 0.0, 7.0),
    OpeningKind.archway => (4.0, 0.0, 7.5),
    OpeningKind.entrance => (3.5, 0.0, 7.0),
    OpeningKind.door => (3.0, 0.0, 7.0),
  };
  for (final size in {want, want * .8, 2.5, 2.0}) {
    if (size > want) continue;
    final s = freeSpot(wall, size, (wish - size / 2).clamp(.3, math.max(.3, wall.length - .3 - size)).toDouble());
    if (s == null) continue;
    final o = Opening(kind, s, s + size, sill, head);
    final f = _sameFloor(plan.floors[level], wall, [...wall.openings, o]);
    if (kind == OpeningKind.entrance) {
      for (final w in f.walls) {
        for (var i = 0; i < w.openings.length; i++) {
          final e = w.openings[i];
          if (e.kind == OpeningKind.entrance && !identical(e, o)) w.openings[i] = Opening(OpeningKind.door, e.from, e.to, e.sill, e.head);
        }
      }
    }
    return (plan.withFloor(f), o);
  }
  return null;
}

// ---- Floors ----

/// Builds another floor on top. [copy] repeats the rooms below, else only the stairs.
HomePlan? addFloor(HomePlan plan, {required bool copy}) {
  if (plan.brief.isFlat || plan.floors.length >= 3 || plan.floors.last.rooms.isEmpty) return null;
  var base = plan;
  if (base.floors.last.ofType(RoomType.stair) == null) {
    final done = addRoom(base, base.floors.last.level, RoomType.stair);
    if (done == null) return null;
    base = done.$1;
  }
  final below = base.floors.last, level = base.floors.length;
  final ids = {for (final r in below.rooms) r.id: 'f$level.${r.id}'};
  RoomType up(RoomType t) => switch (t) {
        RoomType.parking || RoomType.sitout => RoomType.balcony,
        RoomType.living => RoomType.lounge,
        RoomType.dining => RoomType.passage,
        RoomType.kitchen || RoomType.pooja => RoomType.study,
        RoomType.utility => RoomType.store,
        _ => t,
      };
  final rooms = [
    for (final r in below.rooms)
      if (copy || r.type == RoomType.stair)
        Room(ids[r.id]!, up(r.type), r.x, r.y, r.w, r.d, owner: ids[r.owner], name: up(r.type) == r.type ? r.name : up(r.type).label,
            walls: r.walls, floor: r.floor, ceiling: r.ceiling, side: r.type == RoomType.stair ? below.stairSide(r) : null),
  ];
  final next = HomePlan(base.brief, [...base.floors, FloorPlan(level, [])], base.score, base.title,
      bx: base.bx, by: base.by, bw: base.bw, bd: base.bd, carInYard: base.carInYard);
  return withRooms(next, level, rooms, fresh: ids.values.toSet());
}

HomePlan? removeTopFloor(HomePlan plan) => plan.floors.length < 2
    ? null
    : boxed(HomePlan(plan.brief, plan.floors.sublist(0, plan.floors.length - 1), plan.score, plan.title,
        bx: plan.bx, by: plan.by, bw: plan.bw, bd: plan.bd, carInYard: plan.carInYard));

// ---- Advice ----

/// What still needs attention before the home would work, in plain words.
List<String> advice(HomePlan plan) {
  final out = <String>[];
  final ground = plan.floors.first;
  if (ground.rooms.isEmpty) return const ['Add your first room to begin.'];
  if (!ground.walls.any((w) => w.openings.any((o) => o.kind == OpeningKind.entrance))) out.add('There is no main door yet.');
  for (final f in plan.floors) {
    final entered = {for (final w in f.walls) if (w.openings.any((o) => o.walkable)) ...[?w.a, ?w.b]};
    final open = {for (final e in openEdges(f)) if (e.a != null && e.b != null) ...[e.a!, e.b!]};
    final lit = {for (final w in f.walls) if (w.openings.any((o) => o.kind == OpeningKind.window || o.kind == OpeningKind.slider)) ...[?w.a, ?w.b]};
    var shut = false;
    for (final r in f.rooms) {
      if (r.type != RoomType.parking && r.type != RoomType.sitout && !entered.contains(r.id) && !open.contains(r.id)) {
        out.add('${r.name} has no door.');
        shut = true;
      }
      if (r.type.habitable && !lit.contains(r.id)) out.add('${r.name} has no window.');
      if (f.level > 0 && supported(plan.floors[f.level - 1].rooms, r) < .6) out.add('${r.name} has little below to stand on. Ask an engineer.');
    }
    if (!shut && f.rooms.length > 1 && !allReachable(f)) out.add('Some rooms on ${f.level == 0 ? 'the ground floor' : 'floor ${f.level}'} cannot be reached from inside.');
  }
  if (plan.floors.any((f) => f.rooms.any((r) => r.type == RoomType.bedroom)) && !plan.floors.any((f) => f.ofType(RoomType.bath) != null)) {
    out.add('There is no bathroom yet.');
  }
  return out;
}
