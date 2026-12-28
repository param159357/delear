/// Turns room rectangles into walls, doors and windows.
library;

import 'dart:math' as math;

import 'models.dart';

/// Outer walls on a shared side get no windows.
void buildWalls(FloorPlan floor, Brief brief) {
  final flat = brief.isFlat;
  for (final vertical in const [true, false]) {
    _trace(floor, vertical);
  }
  _connect(floor, flat: flat);
  _windows(floor, brief);
}

void _trace(FloorPlan floor, bool vertical) {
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
      final kind = _kind(a, b);
      if (kind != null) floor.walls.add(Wall(vertical, at, s, e, kind, a?.id, b?.id));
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

WallKind? _kind(Room? a, Room? b) {
  if (a == null || b == null) {
    final r = (a ?? b)!;
    if (r.type == RoomType.parking) return null;
    return r.type == RoomType.balcony ? WallKind.rail : WallKind.external;
  }
  final types = {a.type, b.type};
  if (types.contains(RoomType.passage) &&
      (types.contains(RoomType.living) || types.contains(RoomType.lounge) || types.contains(RoomType.stair))) {
    return null; // open plan
  }
  if (types.any((t) => t.openAir)) return WallKind.external;
  return WallKind.internal;
}

void _connect(FloorPlan floor, {required bool flat}) {
  Wall? between(Room a, Room b, double min) {
    Wall? best;
    for (final w in floor.walls) {
      if ({w.a, w.b}.containsAll([a.id, b.id]) && w.length >= min && (best == null || w.length > best.length)) best = w;
    }
    return best;
  }

  void door(Wall w, OpeningKind kind, double width, {bool centre = false}) {
    final size = math.min(width, w.length - 0.8);
    final s = centre ? w.from + (w.length - size) / 2 : w.from + 0.6;
    w.openings.add(Opening(kind, s - w.from, s - w.from + size, 0, 7));
  }

  Room? one(RoomType t) => floor.rooms.where((r) => r.type == t).firstOrNull;
  final passage = one(RoomType.passage);
  final live = one(RoomType.living) ?? one(RoomType.lounge);

  for (final r in floor.rooms) {
    if (r.type == RoomType.passage || r == live || r.type == RoomType.stair || r.type == RoomType.parking) continue;
    if (r.type == RoomType.balcony) {
      for (final o in floor.rooms) {
        if (o != live && o.type != RoomType.bedroom) continue;
        final w = between(r, o, 4);
        if (w != null) door(w, OpeningKind.slider, math.min(7, math.max(3.5, w.length * .45)), centre: w.length > 14);
      }
      continue;
    }
    if (r.owner != null) {
      final w = between(r, floor.room(r.owner)!, 3);
      if (w != null) door(w, OpeningKind.door, 2.5);
      continue;
    }
    if (live != null && (r.type == RoomType.kitchen || passage == null || between(r, passage, 3) == null)) {
      final w = between(r, live, 3.5);
      if (w != null) {
        r.type == RoomType.kitchen
            ? door(w, OpeningKind.archway, math.min(4.5, math.max(3, w.length * .4)), centre: w.length > 12)
            : door(w, OpeningKind.door, 3);
        continue;
      }
    }
    if (passage == null) continue;
    final w = between(r, passage, 3);
    if (w != null) door(w, OpeningKind.door, r.type == RoomType.bath ? 2.5 : 3);
  }

  if (floor.level == 0 && live != null) {
    // A house is entered from the road, a flat from its side (the shared lobby).
    final outside = floor.walls.where((w) => w.kind == WallKind.external && (w.a == null || w.b == null) && {w.a, w.b}.contains(live.id));
    Wall? pick;
    for (final w in outside) {
      final wanted = flat ? w.vertical : !w.vertical && w.b == null;
      if (wanted && (pick == null || w.length > pick.length)) pick = w;
    }
    if (pick != null) door(pick, OpeningKind.entrance, 3.5);
  }
}

void _windows(FloorPlan floor, Brief brief) {
  for (final w in floor.walls) {
    if (w.kind != WallKind.external || (w.a != null && w.b != null)) continue;
    if (w.vertical && (w.a == null ? brief.noWindowsLeft : brief.noWindowsRight)) continue;
    final room = floor.room(w.a ?? w.b)!;
    final start = w.openings.isEmpty ? 0.0 : w.openings.last.to;
    final free = w.length - start;
    void add(double centre, double width, double sill) =>
        w.openings.add(Opening(OpeningKind.window, centre - width / 2, centre + width / 2, sill, 7));

    if (room.type == RoomType.bath || room.type == RoomType.dressing || room.type == RoomType.store) {
      if (free >= 3) add(start + free / 2, 2, 5);
    } else if (room.type == RoomType.passage || room.type == RoomType.pooja || room.type == RoomType.stair) {
      if (free >= 3) add(start + free / 2, 2, 3);
    } else if (room.type.habitable && free >= 4) {
      final n = free >= 16 ? 2 : 1, slot = free / n;
      final sill = room.type == RoomType.kitchen ? 3.5 : room.type == RoomType.living || room.type == RoomType.lounge ? 1.5 : 2.5;
      for (var i = 0; i < n; i++) {
        add(start + slot * (i + .5), math.min(6, slot - 1.6), sill);
      }
    }
  }
}
