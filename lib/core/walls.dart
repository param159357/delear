/// Turns room rectangles into walls, doors and windows.
library;

import 'dart:math' as math;

import 'models.dart';

/// Outer walls on a shared side get no windows.
void buildWalls(FloorPlan floor, Brief brief) {
  traceWalls(floor);
  addDoors(floor, flat: brief.isFlat);
  addWindows(floor, brief);
}

/// Puts up the walls without any doors or windows.
void traceWalls(FloorPlan floor) {
  floor.walls.clear();
  for (final vertical in const [true, false]) {
    _trace(floor, vertical, (a, b, at, from, to) {
      final kind = _kind(floor, a, b, vertical);
      if (kind != null) floor.walls.add(Wall(vertical, at, from, to, kind, a?.id, b?.id));
    });
  }
}

/// The edges between rooms, or around them, where no wall stands.
List<Wall> openEdges(FloorPlan floor) {
  final out = <Wall>[];
  for (final vertical in const [true, false]) {
    _trace(floor, vertical, (a, b, at, from, to) {
      if (_kind(floor, a, b, vertical) == null) out.add(Wall(vertical, at, from, to, WallKind.internal, a?.id, b?.id));
    });
  }
  return out;
}

void _trace(FloorPlan floor, bool vertical, void Function(Room? a, Room? b, double at, double from, double to) found) {
  double lo(Room r) => vertical ? r.x : r.y;
  double hi(Room r) => vertical ? r.right : r.front;
  double from(Room r) => vertical ? r.y : r.x;
  double to(Room r) => vertical ? r.front : r.right;

  final lines = <double>{for (final r in floor.rooms) ...[lo(r), hi(r)]}.toList()..sort();
  for (final at in lines) {
    final before = floor.rooms.where((r) => hi(r) == at).toList();
    final after = floor.rooms.where((r) => lo(r) == at).toList();
    final cuts = <double>{for (final r in [...before, ...after]) ...[from(r), to(r)]}.toList()..sort();
    (Room?, Room?, double, double)? open;
    void close() {
      final (a, b, s, e) = open!;
      found(a, b, at, s, e);
      open = null;
    }

    for (var i = 0; i + 1 < cuts.length; i++) {
      final mid = (cuts[i] + cuts[i + 1]) / 2;
      Room? find(List<Room> l) => l.where((r) => from(r) < mid && to(r) > mid).firstOrNull;
      final a = find(before), b = find(after);
      if (open != null && open!.$1 == a && open!.$2 == b) {
        open = (a, b, open!.$3, cuts[i + 1]);
        continue;
      }
      if (open != null) close();
      if (a != null || b != null) open = (a, b, cuts[i], cuts[i + 1]);
    }
    if (open != null) close();
  }
}

WallKind? _kind(FloorPlan floor, Room? a, Room? b, bool vertical) {
  final rule = floor.rules[FloorPlan.pairKey(a?.id, b?.id)];
  if (rule == false) return null;
  if (a == null || b == null) {
    final r = (a ?? b)!;
    if (r.type == RoomType.parking || r.type == RoomType.sitout) return rule == null ? null : WallKind.external;
    return r.type == RoomType.balcony ? WallKind.rail : WallKind.external;
  }
  if (a.type.openAir && b.type.openAir) return rule == null ? null : WallKind.external;
  final types = {a.type, b.type};
  if (types.any((t) => t.openAir)) return WallKind.external;
  if (rule == null) {
    if (types.contains(RoomType.stair)) {
      // Only the edge the flights start from is open.
      final stair = a.type == RoomType.stair ? a : b, side = stair == a ? (vertical ? 1 : 0) : (vertical ? 3 : 2);
      return floor.stairSide(stair) == side && !_closed.contains(stair == a ? b.type : a.type) ? null : WallKind.internal;
    }
    if (types.every(_flowing.contains) && (types.length == 1 || types.contains(RoomType.passage) || types.contains(RoomType.dining))) return null;
  }
  return WallKind.internal;
}

/// Rooms that open into one another without a wall.
const _flowing = {RoomType.passage, RoomType.living, RoomType.lounge, RoomType.dining};
const _closed = {RoomType.bedroom, RoomType.bath, RoomType.kitchen, RoomType.pooja};

/// Which rooms a door should lead from, best first. Bedrooms and bathrooms open
/// off a passage where there is one, out of sight of guests.
List<RoomType> _ways(RoomType t) => switch (t) {
      RoomType.kitchen => const [RoomType.dining, RoomType.living, RoomType.passage, RoomType.lounge],
      RoomType.utility => const [RoomType.kitchen, RoomType.passage, RoomType.dining],
      RoomType.pooja => const [RoomType.dining, RoomType.living, RoomType.passage, RoomType.lounge],
      RoomType.store => const [RoomType.passage, RoomType.kitchen, RoomType.lounge, RoomType.dining, RoomType.living],
      _ => const [RoomType.passage, RoomType.lounge, RoomType.dining, RoomType.living],
    };

/// Gives rooms their doors: all of them, or just [only] those with these ids.
void addDoors(FloorPlan floor, {required bool flat, Set<String>? only}) {
  Wall? between(Room a, Room b, double min) {
    Wall? best;
    for (final w in floor.walls) {
      if ({w.a, w.b}.containsAll([a.id, b.id]) && w.kind != WallKind.rail && w.length >= min && (best == null || w.length > best.length)) best = w;
    }
    return best;
  }

  void door(Wall w, OpeningKind kind, double width, {bool centre = false}) {
    final size = math.min(width, w.length - .8);
    final s = _gap(w, size, centre: centre);
    if (s == null) return;
    w.openings
      ..add(Opening(kind, s, s + size, 0, 7))
      ..sort((a, b) => a.from.compareTo(b.from));
  }

  final live = floor.heart;
  for (final r in floor.rooms) {
    if (only != null && !only.contains(r.id)) continue;
    if (r == live || r.type == RoomType.passage || r.type == RoomType.stair || r.type == RoomType.parking || r.type == RoomType.sitout) continue;
    if (r.type == RoomType.balcony) {
      for (final o in floor.rooms) {
        if (!const {RoomType.living, RoomType.lounge, RoomType.bedroom, RoomType.dining, RoomType.study}.contains(o.type)) continue;
        final w = between(r, o, 4);
        if (w != null) door(w, OpeningKind.slider, math.min(7, math.max(3.5, w.length * .45)), centre: w.length > 14);
      }
      continue;
    }
    if (_flowing.contains(r.type) && _joined(floor, r)) continue;
    final owner = floor.room(r.owner), own = owner == null ? null : between(r, owner, 3);
    if (own != null) {
      door(own, OpeningKind.door, 2.5);
      continue;
    }
    Wall? best;
    for (final t in _ways(r.type)) {
      for (final o in floor.rooms) {
        if (o.type != t || o == r) continue;
        final w = between(r, o, 3);
        if (w != null && (best == null || w.length > best.length)) best = w;
      }
      if (best != null) break;
    }
    // Better through some other room than not at all.
    if (best == null) {
      for (final o in floor.rooms) {
        if (o == r || o.type.openAir || o.type == RoomType.bath || o.type == RoomType.stair || o.owner != null) continue;
        final w = between(r, o, 3);
        if (w != null && (best == null || w.length > best.length)) best = w;
      }
    }
    if (best == null) continue;
    r.type == RoomType.kitchen
        ? door(best, OpeningKind.archway, math.min(4.5, math.max(3, best.length * .4)), centre: best.length > 12)
        : door(best, OpeningKind.door, const {RoomType.bath, RoomType.store, RoomType.utility, RoomType.dressing}.contains(r.type) ? 2.5 : 3);
  }

  final entered = floor.walls.any((w) => w.openings.any((o) => o.kind == OpeningKind.entrance));
  if (floor.level == 0 && !entered && live != null && (only == null || only.contains(live.id))) {
    var pick = _frontWall(floor, live, flat);
    for (final t in const [RoomType.passage, RoomType.dining, RoomType.lounge, RoomType.kitchen]) {
      for (final r in floor.rooms) {
        if (pick == null && r.type == t) pick = _frontWall(floor, r, flat);
      }
    }
    if (pick != null) door(pick, OpeningKind.entrance, 3.5);
  }
}

/// Whether a room runs into another without a wall between them.
bool _joined(FloorPlan floor, Room r) => openEdges(floor).any((e) => e.a != null && e.b != null && (e.a == r.id || e.b == r.id) && e.length >= 2.5);

/// A house is entered from the road, through the sit-out if it has one; a flat
/// from its side, off the shared lobby.
Wall? _frontWall(FloorPlan floor, Room live, bool flat) {
  Wall? pick;
  var best = 0.0;
  for (final w in floor.walls) {
    if (w.a != live.id && w.b != live.id || w.kind != WallKind.external || w.length < 4) continue;
    final other = floor.room(w.a == live.id ? w.b : w.a);
    if (other != null && !other.type.openAir || other?.type == RoomType.balcony) continue;
    final toRoad = !w.vertical && w.a == live.id;
    final wish = flat
        ? (other == null && w.vertical ? 400 : 100)
        : other?.type == RoomType.sitout ? 500 : other == null && toRoad ? 400 : toRoad ? 300 : other == null ? 200 : 150;
    if (wish + w.length > best) {
      best = wish + w.length;
      pick = w;
    }
  }
  return pick;
}

/// Where an opening of this size fits along a wall, near an end or centred.
double? _gap(Wall w, double size, {bool centre = false}) {
  bool free(double s) => s >= .3 && s + size <= w.length - .3 && w.openings.every((o) => s + size + .3 <= o.from || s >= o.to + .3);
  final first = centre ? (w.length - size) / 2 : math.min(.6, w.length - size - .4);
  if (free(first)) return first;
  for (var s = .5; s + size <= w.length; s += .25) {
    if (free(s)) return s;
  }
  return null;
}

/// Outer walls on a shared side get no windows. [only] limits it to some rooms.
void addWindows(FloorPlan floor, Brief brief, {Set<String>? only}) {
  for (final w in floor.walls) {
    if (w.kind != WallKind.external) continue;
    final a = floor.room(w.a), b = floor.room(w.b);
    if (a != null && b != null) {
      // Rooms also look out through a sit-out.
      if (a.type != RoomType.sitout && b.type != RoomType.sitout) continue;
    } else if (w.vertical && (a == null ? brief.noWindowsLeft : brief.noWindowsRight)) {
      continue;
    }
    final room = a == null || b != null && a.type.openAir ? b! : a;
    if (room.type.openAir || only != null && !only.contains(room.id)) continue;
    if (only != null && w.openings.any((o) => o.kind == OpeningKind.window)) continue;
    final start = w.openings.isEmpty ? 0.0 : w.openings.last.to;
    final free = w.length - start;
    void add(double centre, double width, double sill) =>
        w.openings.add(Opening(OpeningKind.window, centre - width / 2, centre + width / 2, sill, 7));

    if (const {RoomType.bath, RoomType.dressing, RoomType.store}.contains(room.type)) {
      if (free >= 3) add(start + free / 2, 2, 5);
    } else if (const {RoomType.passage, RoomType.pooja, RoomType.stair, RoomType.utility}.contains(room.type)) {
      if (free >= 3) add(start + free / 2, 2, room.type == RoomType.utility ? 3.5 : 3);
    } else if (free >= 4) {
      final n = free >= 16 ? 2 : 1, slot = free / n;
      final sill = room.type == RoomType.kitchen ? 3.5 : room.type == RoomType.living || room.type == RoomType.lounge ? 1.5 : 2.5;
      for (var i = 0; i < n; i++) {
        add(start + slot * (i + .5), math.min(6, slot - 1.6), sill);
      }
    }
  }
}
