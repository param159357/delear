/// Plots that are not rectangles: slanted sides, cut corners, triangles.
///
/// An outline is a list of corners in feet, in the same directions as the plan
/// (road at the bottom), moved so that it starts at 0, 0.
library;

import 'dart:math' as math;

import 'models.dart';

typedef Corner = (double x, double y);

const _tiny = .02;

/// Moves an outline to 0, 0. Also drops doubled corners, and corners on a straight line.
List<Corner> tidy(List<Corner> corners) {
  final c = [...corners];
  for (var i = 0; i < c.length && c.length > 2;) {
    final a = c[(i + c.length - 1) % c.length], b = c[i], n = c[(i + 1) % c.length];
    final cross = (b.$1 - a.$1) * (n.$2 - b.$2) - (b.$2 - a.$2) * (n.$1 - b.$1);
    final long = _dist(a, n);
    if (_dist(a, b) < .05 || (long > .05 && cross.abs() / long < .03)) {
      c.removeAt(i);
      i = 0;
    } else {
      i++;
    }
  }
  if (c.isEmpty) return c;
  final x = c.map((p) => p.$1).reduce(math.min), y = c.map((p) => p.$2).reduce(math.min);
  double exact(double v) => (v * 100).roundToDouble() / 100;
  return [for (final p in c) (exact(p.$1 - x), exact(p.$2 - y))];
}

double _dist(Corner a, Corner b) => math.sqrt((a.$1 - b.$1) * (a.$1 - b.$1) + (a.$2 - b.$2) * (a.$2 - b.$2));

double sideLength(List<Corner> o, int i) => _dist(o[i], o[(i + 1) % o.length]);

double outlineWidth(List<Corner> o) => o.map((p) => p.$1).reduce(math.max);
double outlineDepth(List<Corner> o) => o.map((p) => p.$2).reduce(math.max);

double outlineArea(List<Corner> o) => _signed(o).abs();

double _signed(List<Corner> o) {
  var sum = 0.0;
  for (var i = 0; i < o.length; i++) {
    final a = o[i], b = o[(i + 1) % o.length];
    sum += a.$1 * b.$2 - b.$1 * a.$2;
  }
  return sum / 2;
}

/// Whether two sides cross or touch where they should not.
bool tangled(List<Corner> o) {
  double turn(Corner a, Corner b, Corner c) => (b.$1 - a.$1) * (c.$2 - a.$2) - (b.$2 - a.$2) * (c.$1 - a.$1);
  for (var i = 0; i < o.length; i++) {
    for (var j = i + 1; j < o.length; j++) {
      if (j == i + 1 || (i == 0 && j == o.length - 1)) continue;
      final a = o[i], b = o[(i + 1) % o.length], c = o[j], d = o[(j + 1) % o.length];
      if (turn(a, b, c) * turn(a, b, d) <= 0 && turn(c, d, a) * turn(c, d, b) <= 0) return true;
    }
  }
  return false;
}

/// A plot with a road in front from its four sides. Without the diagonal, from
/// the front left to the back right corner, the front left corner is taken as
/// square. Null when sides of these lengths cannot meet.
List<Corner>? fourSides(double front, double right, double back, double left, [double? diagonal]) {
  // Worked out with the road along the bottom and heights going up.
  (Corner, Corner)? meet(Corner a, double ra, Corner b, double rb) {
    final d = _dist(a, b);
    if (d < .01 || d > ra + rb || d < (ra - rb).abs()) return null;
    final k = (ra * ra - rb * rb + d * d) / (2 * d), h = math.sqrt(math.max(0, ra * ra - k * k));
    final ux = (b.$1 - a.$1) / d, uy = (b.$2 - a.$2) / d, mx = a.$1 + ux * k, my = a.$2 + uy * k;
    return ((mx - uy * h, my + ux * h), (mx + uy * h, my - ux * h));
  }

  const a = (0.0, 0.0);
  final b = (front, 0.0);
  final Corner c, d;
  if (diagonal == null) {
    d = (0, left);
    final two = meet(b, right, d, back);
    if (two == null) return null;
    // The corner away from the front left one.
    c = _dist(two.$1, a) > _dist(two.$2, a) ? two.$1 : two.$2;
  } else {
    final far = meet(a, diagonal, b, right);
    if (far == null) return null;
    c = far.$1.$2 > far.$2.$2 ? far.$1 : far.$2;
    final two = meet(a, left, c, back);
    if (two == null) return null;
    double side(Corner p) => c.$1 * p.$2 - c.$2 * p.$1;
    d = side(two.$1) > side(two.$2) ? two.$1 : two.$2;
  }
  final out = tidy([for (final p in [a, b, c, d]) (p.$1, -p.$2)]);
  return out.length < 3 || tangled(out) ? null : out;
}

/// A rectangle with one corner missing: 0 back left, 1 back right, 2 front right, 3 front left.
List<Corner> cutCorner(double w, double d, int corner, double cw, double cd) => tidy(switch (corner) {
      0 => [(cw, 0), (w, 0), (w, d), (0, d), (0, cd), (cw, cd)],
      1 => [(0, 0), (w - cw, 0), (w - cw, cd), (w, cd), (w, d), (0, d)],
      2 => [(0, 0), (w, 0), (w, d - cd), (w - cw, d - cd), (w - cw, d), (0, d)],
      _ => [(0, 0), (w, 0), (w, d), (cw, d), (cw, d - cd), (0, d - cd)],
    });

/// Whether a point lies in the outline, or on its edge.
bool inOutline(List<Corner> o, double x, double y) {
  var odd = false;
  for (var i = 0; i < o.length; i++) {
    final a = o[i], b = o[(i + 1) % o.length];
    if (_toSide(a, b, x, y) < _tiny) return true;
    if ((a.$2 > y) != (b.$2 > y) && x < a.$1 + (y - a.$2) / (b.$2 - a.$2) * (b.$1 - a.$1)) odd = !odd;
  }
  return odd;
}

double _toSide(Corner a, Corner b, double x, double y) {
  final dx = b.$1 - a.$1, dy = b.$2 - a.$2, l = dx * dx + dy * dy;
  final t = l == 0 ? 0.0 : (((x - a.$1) * dx + (y - a.$2) * dy) / l).clamp(0.0, 1.0);
  return _dist((a.$1 + dx * t, a.$2 + dy * t), (x, y));
}

/// How far a side stays from a rectangle; 0 when it runs through it.
double _apart(Corner a, Corner b, double x0, double y0, double x1, double y1) {
  var t0 = 0.0, t1 = 1.0;
  var outside = false;
  for (final (p, v, lo, hi) in [(a.$1, b.$1 - a.$1, x0 + _tiny, x1 - _tiny), (a.$2, b.$2 - a.$2, y0 + _tiny, y1 - _tiny)]) {
    if (v.abs() < 1e-9) {
      if (p <= lo || p >= hi) outside = true;
      continue;
    }
    t0 = math.max(t0, math.min((lo - p) / v, (hi - p) / v));
    t1 = math.min(t1, math.max((lo - p) / v, (hi - p) / v));
  }
  if (!outside && t0 < t1) return 0;
  double toBox(Corner p) => _dist(p, (p.$1.clamp(x0, x1).toDouble(), p.$2.clamp(y0, y1).toDouble()));
  return [toBox(a), toBox(b), for (final (x, y) in [(x0, y0), (x1, y0), (x0, y1), (x1, y1)]) _toSide(a, b, x, y)].reduce(math.min);
}

/// Whether a rectangle fits on the plot. With [spaced], the open space the
/// owner asked for stays free along each side.
bool plotHolds(Brief b, double x, double y, double w, double d, {bool spaced = false}) {
  final o = b.outline;
  if (x < -.01 || y < -.01 || x + w > b.width + .01 || y + d > b.depth + .01) return false;
  if (o == null) return true;
  if (!inOutline(o, x + w / 2, y + d / 2)) return false;
  final way = _signed(o) > 0 ? 1 : -1;
  for (var i = 0; i < o.length; i++) {
    final p = o[i], q = o[(i + 1) % o.length], long = _dist(p, q);
    // Which way this side looks: to the road, to the back or sideways.
    final out = -way * (q.$1 - p.$1) / math.max(long, .01);
    final keep = !spaced || b.isFlat ? 0.0 : out > .7 ? b.openFront : out < -.7 ? b.openBack : b.openSides;
    final gap = _apart(p, q, x, y, x + w, y + d);
    if (gap < keep - _tiny) return false;
    // A side running through the rectangle.
    if (keep == 0 && gap == 0 && _cuts(p, q, x, y, x + w, y + d)) return false;
  }
  return true;
}

bool _cuts(Corner a, Corner b, double x0, double y0, double x1, double y1) {
  var t0 = 0.0, t1 = 1.0;
  for (final (p, v, lo, hi) in [(a.$1, b.$1 - a.$1, x0 + _tiny, x1 - _tiny), (a.$2, b.$2 - a.$2, y0 + _tiny, y1 - _tiny)]) {
    if (v.abs() < 1e-9) {
      if (p <= lo || p >= hi) return false;
      continue;
    }
    t0 = math.max(t0, math.min((lo - p) / v, (hi - p) / v));
    t1 = math.min(t1, math.max((lo - p) / v, (hi - p) / v));
  }
  return t0 < t1;
}

double plotArea(Brief b) => b.outline == null ? b.width * b.depth : outlineArea(b.outline!);

/// Good places for a house on an odd plot, as (x, y, width, depth). Some reach
/// a little over the edge; rooms there are cut back to fit.
List<(double, double, double, double)> housePlaces(Brief b, {bool whole = false, double front = 0, int most = 10}) {
  final cols = b.width.floor(), rows = b.depth.floor();
  // How many good square feet lie above and left of each point.
  final sum = [for (var y = 0; y <= rows; y++) List.filled(cols + 1, 0)];
  for (var y = 0; y < rows; y++) {
    for (var x = 0; x < cols; x++) {
      final ok = y + 1 <= b.depth - front && plotHolds(b, x + .1, y + .1, .8, .8, spaced: true);
      sum[y + 1][x + 1] = (ok ? 1 : 0) + sum[y][x + 1] + sum[y + 1][x] - sum[y][x];
    }
  }
  final all = <(double, (double, double, double, double))>[];
  for (var w = 14; w <= math.min(cols, 60); w++) {
    for (var d = 18; d <= rows; d++) {
      (double, (double, double, double, double))? best;
      for (var y = 0; y + d <= rows; y++) {
        for (var x = 0; x + w <= cols; x++) {
          final good = sum[y + d][x + w] - sum[y][x + w] - sum[y + d][x] + sum[y][x], off = w * d - good;
          if (off > (whole ? 0 : w * d * .3)) continue;
          // Near the road is a little better than far from it.
          final worth = good - off * 1.6 + y * .4;
          if (best == null || worth > best.$1) best = (worth, (x.toDouble(), y.toDouble(), w.toDouble(), d.toDouble()));
        }
      }
      if (best != null) all.add(best);
    }
  }
  all.sort((p, q) => q.$1.compareTo(p.$1));
  final out = <(double, double, double, double)>[];
  for (final (_, r) in all) {
    if (out.length >= most) break;
    if (whole && !plotHolds(b, r.$1, r.$2, r.$3, r.$4, spaced: true)) continue;
    if (out.every((o) => (o.$1 - r.$1).abs() + (o.$2 - r.$2).abs() + (o.$3 - r.$3).abs() + (o.$4 - r.$4).abs() >= 4)) out.add(r);
  }
  return out;
}

/// The middle of a free 9 by 16 ft spot for a car near the road, clear of [house].
Corner? carSpot(Brief b, List<Room> house) {
  for (var y = b.depth - 16.5; y >= b.depth * .4; y -= 1) {
    final free = <double>[
      for (var x = .5; x + 9 <= b.width; x += .5)
        if (plotHolds(b, x, y, 9, 16) && !house.any((r) => r.x < x + 9 && r.right > x && r.y < y + 16.5 && r.front > y)) x + 4.5,
    ];
    if (free.isNotEmpty) return (free[free.length ~/ 2], y + 8);
  }
  return null;
}

/// Smallest size a room may be cut back to: short side and area.
const _least = <RoomType, (double, double)>{
  RoomType.living: (10, 115), RoomType.lounge: (8, 80), RoomType.kitchen: (6.5, 50), RoomType.bedroom: (9, 90), RoomType.bath: (4, 22),
  RoomType.dining: (7.5, 60), RoomType.passage: (3, 9), RoomType.pooja: (3.5, 14), RoomType.study: (7, 56), RoomType.store: (3.5, 12),
  RoomType.utility: (3.5, 14), RoomType.dressing: (4, 18), RoomType.sitout: (4, 24), RoomType.balcony: (3, 18), RoomType.parking: (9, 130),
};
const _spare = {RoomType.sitout, RoomType.balcony, RoomType.utility, RoomType.store, RoomType.study, RoomType.dressing};

/// Cuts rooms back to the plot. Null when a room the home needs does not fit.
List<Room>? cutToPlot(Brief b, List<Room> rooms) {
  final out = <Room>[];
  for (final r in rooms) {
    if (plotHolds(b, r.x, r.y, r.w, r.d, spaced: true)) {
      out.add(r);
      continue;
    }
    final (side, area) = _least[r.type] ?? (999.0, 999.0);
    Room? best;
    for (final (right, front) in const [(false, false), (false, true), (true, false), (true, true)]) {
      for (var w = r.w; w >= side; w -= .5) {
        if (best != null && w * r.d <= best.area) break;
        for (var d = r.d; d >= side && w * d >= area; d -= .5) {
          if (best != null && w * d <= best.area) break;
          final x = right ? r.right - w : r.x, y = front ? r.front - d : r.y;
          if (!plotHolds(b, x, y, w, d, spaced: true)) continue;
          best = r.at(x, y, w, d);
          break;
        }
      }
    }
    if (best != null) {
      out.add(best);
    } else if (!_spare.contains(r.type)) {
      return null;
    }
  }
  final ids = {for (final r in out) r.id};
  return [
    for (final r in out)
      r.owner == null || ids.contains(r.owner) ? r : Room(r.id, r.type, r.x, r.y, r.w, r.d, side: r.side),
  ];
}

/// Whether at least [least] feet of some side of a room look outside.
bool looksOut(List<Room> rooms, Room r, [double least = 3]) {
  for (final (vertical, at) in [(true, r.x), (true, r.right), (false, r.y), (false, r.front)]) {
    var covered = 0.0;
    for (final o in rooms) {
      if (o == r || o.type.openAir) continue;
      final beside = vertical ? (at == r.x ? o.right : o.x) : (at == r.y ? o.front : o.y);
      if ((beside - at).abs() > .01) continue;
      covered += math.max(0, vertical ? math.min(o.front, r.front) - math.max(o.y, r.y) : math.min(o.right, r.right) - math.max(o.x, r.x));
    }
    if ((vertical ? r.d : r.w) - covered >= least) return true;
  }
  return false;
}
