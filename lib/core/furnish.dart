/// Places furniture against walls, keeping doorways clear.
library;

import 'dart:math' as math;

import 'models.dart';

class _Box {
  const _Box(this.x0, this.y0, this.x1, this.y1);
  final double x0, y0, x1, y1;
  bool hits(_Box o) => x0 < o.x1 - .01 && x1 > o.x0 + .01 && y0 < o.y1 - .01 && y1 > o.y0 + .01;
}

/// Furnishes every room, or just [only] those with these ids.
///
/// Each [variant] above 0 favours another wall for the main pieces.
void furnish(FloorPlan floor, {Set<String>? only, int variant = 0}) {
  for (final r in floor.rooms) {
    if (only == null || only.contains(r.id)) _Placer(floor, r, variant).run();
  }
}

Room? roomAt(FloorPlan floor, double x, double y) =>
    floor.rooms.where((r) => x > r.x && x < r.right && y > r.y && y < r.front).firstOrNull;

/// Whether an item stands inside one room, clear of doors and other furniture.
///
/// [loose] is for things placed by hand: they may stand in open edges between
/// rooms and near doors, as long as the way through stays free.
bool fits(FloorPlan floor, Furniture f, {Furniture? instead, bool loose = false}) {
  if (loose) return _fitsLoosely(floor, f, instead);
  final room = roomAt(floor, f.x, f.y);
  return room != null && _Placer._around(floor, room, instead)._free(_Placer._rect(f));
}

bool _fitsLoosely(FloorPlan floor, Furniture f, Furniture? instead) {
  final b = _Placer._rect(f);
  for (final (x, y) in [(f.x, f.y), (b.x0 + .01, b.y0 + .01), (b.x1 - .01, b.y0 + .01), (b.x0 + .01, b.y1 - .01), (b.x1 - .01, b.y1 - .01)]) {
    final r = floor.rooms.where((r) => x >= r.x && x <= r.right && y >= r.y && y <= r.front).firstOrNull;
    if (r == null || r.type == RoomType.stair) return false;
  }
  for (final w in floor.walls) {
    final t = w.kind == WallKind.rail ? .1 : f.type == 'rug' ? .05 : .24;
    if (b.hits(w.vertical ? _Box(w.at - t, w.from, w.at + t, w.to) : _Box(w.from, w.at - t, w.to, w.at + t))) return false;
    if (f.type == 'rug') continue;
    for (final o in w.openings.where((o) => o.walkable)) {
      final s = w.from + o.from + .2, e = w.from + o.to - .2;
      if (b.hits(w.vertical ? _Box(w.at - 1.2, s, w.at + 1.2, e) : _Box(s, w.at - 1.2, e, w.at + 1.2))) return false;
    }
  }
  return f.clear || !floor.furniture.any((o) => !identical(o, instead) && !o.clear && b.hits(_Placer._rect(o)));
}

/// The best free place for a new item in a room, or null when it is full.
Furniture? findPlace(FloorPlan floor, Room room, String type, double w, double d) {
  final p = _Placer._around(floor, room, null);
  final against = p._against(type, w, d, corner: type != 'bed' && type != 'sofa');
  if (against != null) return against;
  for (var x = room.x + 1; x < room.right; x += .5) {
    for (var y = room.y + 1; y < room.front; y += .5) {
      for (final t in const [0, 1]) {
        final f = Furniture(type, x, y, w, d, t);
        if (p._free(_Placer._rect(f))) return f;
      }
    }
  }
  return null;
}

/// Takes down pictures that something now stands in front of.
void clearPictures(FloorPlan floor, Furniture f) => floor.furniture.removeWhere(
    (o) => o.hangs && _tall.contains(f.type) && _Placer._rect(o, .3).hits(_Placer._rect(f)));

const _tall = {'crockery', 'jaali', 'bunk', 'dresser', 'console', 'wardrobe', 'fridge', 'tv', 'bookshelf', 'cabinet', 'mandir', 'art'};

/// The pieces that decide how a room is laid out.
const _leading = {'tv', 'bed', 'counter', 'desk', 'mandir', 'wc'};

class _Placer {
  _Placer(this.floor, this.r, [this.variant = 0]) {
    inner = _Box(r.x + .4, r.y + .4, r.right - .4, r.front - .4);
    for (final w in floor.walls) {
      if (w.a != r.id && w.b != r.id) continue;
      for (final o in w.openings) {
        final s = w.from + o.from, e = w.from + o.to;
        final side = w.vertical ? (w.at == r.x ? 1 : 3) : (w.at == r.y ? 0 : 2);
        if (o.walkable) {
          final deep = r.type == RoomType.kitchen || r.type == RoomType.utility ? 1.9 : 2.6;
          blocked.add(w.vertical ? _Box(w.at - deep, s, w.at + deep, e) : _Box(s, w.at - deep, e, w.at + deep));
        } else {
          windows.add((side, s, e));
        }
      }
    }
    // Edges without a wall (open plan) cannot hold furniture.
    for (final o in floor.rooms) {
      if (o == r) continue;
      if (_walled(o)) continue;
      final x0 = math.max(o.x, r.x), x1 = math.min(o.right, r.right);
      final y0 = math.max(o.y, r.y), y1 = math.min(o.front, r.front);
      if (x1 < x0 || y1 < y0 || (x1 == x0 && y1 == y0)) continue;
      blocked.add(_Box(x0 - (x1 == x0 ? 3 : 0), y0 - (y1 == y0 ? 3 : 0), x1 + (x1 == x0 ? 3 : 0), y1 + (y1 == y0 ? 3 : 0)));
    }
  }

  factory _Placer._around(FloorPlan floor, Room r, Furniture? except) {
    final p = _Placer(floor, r);
    p.placed.addAll([for (final o in floor.furniture) if (!identical(o, except) && !o.clear) _rect(o)]);
    return p;
  }

  final FloorPlan floor;
  final Room r;
  final int variant;
  late final _Box inner;
  final blocked = <_Box>[];
  final placed = <_Box>[];
  final windows = <(int, double, double)>[];

  bool _walled(Room o) {
    final touches = (o.right == r.x || o.x == r.right || o.front == r.y || o.y == r.front);
    return !touches || floor.walls.any((w) => {w.a, w.b}.containsAll([o.id, r.id]));
  }

  bool _free(_Box b) =>
      b.x0 >= inner.x0 - .01 && b.y0 >= inner.y0 - .01 && b.x1 <= inner.x1 + .01 && b.y1 <= inner.y1 + .01 &&
      !blocked.any(b.hits) && !placed.any(b.hits);

  static _Box _rect(Furniture f, [double grow = 0]) =>
      _Box(f.x - f.spanX / 2 - grow, f.y - f.spanY / 2 - grow, f.x + f.spanX / 2 + grow, f.y + f.spanY / 2 + grow);

  Furniture? put(Furniture f) {
    if (!_free(_rect(f))) return null;
    floor.furniture.add(f);
    placed.add(_rect(f));
    return f;
  }

  /// Backs an item against a wall. Turn n puts its back on the wall it faces away from.
  Furniture? wall(String type, double w, double d,
      {bool corner = false, bool tall = false, double side = 0, double front = 0, double keep = 0, int? turn}) {
    final best = _against(type, w, d, corner: corner, tall: tall, side: side, front: front, keep: keep, turn: turn);
    if (best == null) return null;
    put(best);
    if (keep > 0) placed.add(_ahead(best, keep));
    return best;
  }

  Furniture? _against(String type, double w, double d, {bool corner = false, bool tall = false, double side = 0, double front = 0, double keep = 0, int? turn}) {
    Furniture? best;
    var bestCost = double.infinity;
    for (final t in turn == null ? const [0, 1, 2, 3] : [turn]) {
      final alongX = t.isEven;
      final lo = alongX ? inner.x0 : inner.y0, hi = alongX ? inner.x1 : inner.y1;
      if (hi - lo < w) continue;
      final steps = ((hi - lo - w) / .5).ceil();
      for (var i = 0; i <= steps; i++) {
        final c = math.min(lo + w / 2 + i * .5, hi - w / 2);
        final f = switch (t) {
          0 => Furniture(type, c, inner.y0 + d / 2, w, d, 0),
          2 => Furniture(type, c, inner.y1 - d / 2, w, d, 2),
          1 => Furniture(type, inner.x0 + d / 2, c, w, d, 1),
          _ => Furniture(type, inner.x1 - d / 2, c, w, d, 3),
        };
        final b = _rect(f);
        if (keep > 0 && !_free(_ahead(f, keep))) continue;
        final room = _Box(b.x0 - (alongX ? side : 0), b.y0 - (alongX ? 0 : side), b.x1 + (alongX ? side : 0), b.y1 + (alongX ? 0 : side));
        if (!_free(b) || (side > 0 && !_free(room))) continue;
        var cost = (c - (lo + hi) / 2).abs() / (hi - lo) * (corner ? -1 : 1);
        if (tall && windows.any((e) => e.$1 == t && c - w / 2 < e.$3 && c + w / 2 > e.$2)) cost += 5;
        // Prefer looking down the longer side of the room.
        cost += (alongX ? r.d : r.w) >= (alongX ? r.w : r.d) ? 0 : .6;
        if (front > 0 && (alongX ? r.d : r.w) - d < front) cost += 3;
        if (variant > 0 && _leading.contains(type) && t == variant % 4) cost -= 2;
        if (cost < bestCost - 1e-9) {
          bestCost = cost;
          best = f;
        }
      }
    }
    return best;
  }

  /// The floor space directly in front of an item, such as where a chair goes.
  static _Box _ahead(Furniture f, double by) {
    final b = _rect(f);
    return switch (f.turn) {
      0 => _Box(b.x0, b.y1, b.x1, b.y1 + by),
      2 => _Box(b.x0, b.y0 - by, b.x1, b.y0),
      1 => _Box(b.x1, b.y0, b.x1 + by, b.y1),
      _ => _Box(b.x0 - by, b.y0, b.x0, b.y1),
    };
  }

  /// Hangs a picture on each plain stretch of wall, clear of tall furniture.
  void pictures() {
    for (var t = 0; t < 4; t++) {
      final alongX = t.isEven, len = alongX ? r.w : r.d;
      final owner = floor.furniture.where((f) => f.turn == t && (f.type == 'sofa' || f.type == 'desk') && _inRoom(f)).firstOrNull;
      final w = len > 11 ? 4.0 : 2.4, c = owner == null ? (alongX ? r.cx : r.cy) : (alongX ? owner.x : owner.y);
      if (len < 6) continue;
      final f = switch (t) {
        0 => Furniture('art', c, r.y + .3, w, .12, 0),
        2 => Furniture('art', c, r.front - .3, w, .12, 2),
        1 => Furniture('art', r.x + .3, c, w, .12, 1),
        _ => Furniture('art', r.right - .3, c, w, .12, 3),
      };
      final b = _rect(f, .3);
      if (blocked.any(b.hits) || windows.any((e) => e.$1 == t && c - w / 2 < e.$3 + 1 && c + w / 2 > e.$2 - 1)) continue;
      if (floor.furniture.any((o) => (_tall.contains(o.type) || o.type == 'bed') && _rect(o).hits(b))) continue;
      floor.furniture.add(f);
    }
  }

  bool _inRoom(Furniture f) => f.x > r.x && f.x < r.right && f.y > r.y && f.y < r.front;

  /// Places an item [gap] in front of another, on its axis.
  Furniture? before(Furniture f, String type, double w, double d, double gap, {bool face = false}) {
    final dist = f.d / 2 + gap + d / 2;
    final (dx, dy) = const [(0.0, 1.0), (1.0, 0.0), (0.0, -1.0), (-1.0, 0.0)][f.turn];
    return put(Furniture(type, f.x + dx * dist, f.y + dy * dist, w, d, face ? (f.turn + 2) % 4 : f.turn));
  }

  void beside(Furniture f, String type, double w, double d) {
    for (final s in const [-1, 1]) {
      final off = s * (f.w / 2 + w / 2 + .1), back = f.d / 2 - d / 2;
      final item = switch (f.turn) {
        0 => Furniture(type, f.x + off, f.y - back, w, d, 0),
        2 => Furniture(type, f.x + off, f.y + back, w, d, 2),
        1 => Furniture(type, f.x - back, f.y + off, w, d, 1),
        _ => Furniture(type, f.x + back, f.y + off, w, d, 3),
      };
      put(item);
    }
  }

  void run() {
    switch (r.type) {
      case RoomType.living || RoomType.lounge:
        // The TV takes a plain wall and the sofa faces it. In a small room the
        // sofa comes first.
        final early = r.area < 150 ? wall('sofa', 5, 2.8, tall: true) ?? wall('sofa', 4, 2.6) : null;
        final tv = (early == null ? null : wall('tv', 4, 1.4, turn: (early.turn + 2) % 4)) ??
            wall('tv', 5, 1.4, tall: true, front: 9) ?? wall('tv', 4, 1.4, tall: true);
        final facing = tv == null ? null : (tv.turn + 2) % 4;
        final sofa = early ?? (facing == null ? null : wall('sofa', r.area > 150 ? 7 : 5.5, 3, turn: facing) ?? wall('sofa', 5, 2.8, turn: facing)) ??
            wall('sofa', 5.5, 3) ?? wall('sofa', 5, 2.8) ?? wall('sofa', 4, 2.6);
        if (sofa != null) before(sofa, 'coffee', 3.4, 1.9, 1.2);
        if (r.type == RoomType.living && r.area >= 200 && floor.ofType(RoomType.dining) == null) {
          _dining();
        }
        wall('armchair', 2.6, 2.6, corner: true);
        wall('plant', 1.4, 1.4, corner: true);
      case RoomType.bedroom:
        final big = r.area >= 115;
        final bed = wall('bed', big ? 6 : 5, 6.8, side: big ? 1.7 : 0, front: 2.5, tall: true) ??
            wall('bed', 5, 6.6, side: 1, tall: true) ?? wall('bed', 3.5, 6.4, corner: true);
        if (bed != null) beside(bed, 'nightstand', 1.4, 1.3);
        wall('wardrobe', big ? 6 : 4.5, 2, corner: true, tall: true) ?? wall('wardrobe', 3, 2, corner: true, tall: true);
        if (r.area >= 130) wall('desk', 3.6, 1.8, corner: true, keep: 1.8);
        if (r.area >= 150) wall('plant', 1.3, 1.3, corner: true);
      case RoomType.dining:
        _dining();
        wall('cabinet', 3.5, 1.6, corner: true, tall: true);
        wall('plant', 1.3, 1.3, corner: true);
      case RoomType.utility:
        wall('washer', 2.1, 2.1, corner: true);
        wall('sink', 2, 1.6, corner: true);
      case RoomType.sitout:
        wall('bench', 4, 1.5) ?? wall('bench', 3, 1.5);
        wall('plant', 1.3, 1.3, corner: true);
      case RoomType.kitchen:
        final long = math.max(inner.x1 - inner.x0, inner.y1 - inner.y0);
        for (var w = math.min(long, 11.0); w >= 3; w -= .5) {
          if (wall('counter', w, 2, front: 3) != null) break;
        }
        wall('fridge', 2.5, 2.3, corner: true, tall: true);
        if (r.area >= 85) wall('cabinet', 3.5, 1.6, corner: true, tall: true);
      case RoomType.bath:
        wall('wc', 1.5, 2.2, corner: true);
        wall('shower', 2.8, 2.8, corner: true);
        wall('basin', 1.9, 1.5, corner: true) ?? wall('basin', 1.4, 1.2, corner: true);
      case RoomType.study:
        final desk = wall('desk', 4.5, 2, keep: 1.8) ?? wall('desk', 3.4, 1.8, corner: true, keep: 1.6) ?? wall('desk', 3, 1.8, corner: true);
        wall('bookshelf', 4, 1.1, corner: true, tall: true) ?? wall('bookshelf', 2.6, 1.1, corner: true, tall: true);
        if (desk != null) wall('armchair', 2.6, 2.6, corner: true);
      case RoomType.pooja:
        wall('mandir', 2.6, 1.5) ?? wall('mandir', 2, 1.2);
      case RoomType.dressing:
        wall('wardrobe', 4, 1.8, tall: true) ?? wall('wardrobe', 2.6, 1.8, tall: true);
      case RoomType.store:
        wall('bookshelf', 3, 1.1, tall: true) ?? wall('bookshelf', 2, 1.1, tall: true);
      case RoomType.parking:
        final alongY = r.d >= r.w;
        if (math.max(r.w, r.d) >= 13.5 && math.min(r.w, r.d) >= 7.5) {
          floor.furniture.add(alongY ? Furniture('car', r.cx, r.cy, 5.8, 13, 0) : Furniture('car', r.cx, r.cy, 5.8, 13, 1));
        }
      case RoomType.balcony:
        wall('plant', 1.3, 1.3, corner: true);
        wall('plant', 1.3, 1.3, corner: true);
      case RoomType.passage || RoomType.stair:
        break;
    }
    if ((r.type.habitable && r.type != RoomType.kitchen) || r.type == RoomType.dining) pictures();
  }

  /// The free spot nearest a corner that leaves space to pull chairs out.
  void _dining() {
    final central = r.type == RoomType.dining;
    for (final (w, d, room) in [(5.0, 3.0, 1.9), (3.2, 3.0, 1.9), if (central) (3.2, 2.6, 1.3)]) {
      Furniture? best;
      var far = double.negativeInfinity;
      for (var x = inner.x0; x <= inner.x1; x += .5) {
        for (var y = inner.y0; y <= inner.y1; y += .5) {
          for (final t in const [0, 1]) {
            final f = Furniture('dining', x, y, w, d, t);
            final b = _rect(f, room);
            // A table in the middle may stand near the open edges of its room.
            if (central ? b.x0 < inner.x0 || b.y0 < inner.y0 || b.x1 > inner.x1 || b.y1 > inner.y1 || placed.any(b.hits) : !_free(b)) continue;
            final dist = ((x - r.cx).abs() + (y - r.cy).abs()) * (central ? -1 : 1);
            if (dist > far) {
              far = dist;
              best = f;
            }
          }
        }
      }
      if (best != null) {
        floor.furniture.add(best);
        placed.add(_rect(best, room));
        return;
      }
    }
  }
}
