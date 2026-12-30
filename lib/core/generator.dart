/// Rules-based layout generator.
///
/// Most homes come from family.dart. Narrow plots, and requests it cannot fill,
/// use the corridor plans made here.
///
/// A corridor layout has a "head" (living room, optionally with a kitchen, porch or
/// bedroom beside it) and a passage running from it with a column of rooms on
/// one or both sides. Running the passage front-to-back or side-to-side, and
/// varying sizes and room order, gives many candidates; the best few that
/// differ from each other are returned. The search is deterministic, so a
/// brief always gives the same plans.
library;

import 'dart:math' as math;

import 'edit.dart' show allReachable;
import 'family.dart';
import 'furnish.dart';
import 'models.dart';
import 'plot.dart';
import 'walls.dart';

class LayoutResult {
  const LayoutResult(this.plans, {this.problem, this.suggestion});
  final List<HomePlan> plans;
  final String? problem;

  /// The closest brief that does work, when this one does not.
  final Brief? suggestion;
}

LayoutResult generateLayouts(Brief brief, {int count = 5}) {
  final bad = brief.validate();
  if (bad != null) return LayoutResult(const [], problem: bad);
  final plans = _search(brief, count);
  if (plans.isNotEmpty) return LayoutResult(plans);
  final options = <Brief>[
    if (brief.parking) brief.copyWith(parking: false),
    if (!brief.isFlat && brief.floors < 3)
      brief.copyWith(floors: brief.floors + 1, bathrooms: math.max(brief.bathrooms, brief.floors + 1)),
    for (var b = brief.bedrooms - 1; b >= math.max(1, brief.floors - 1); b--)
      brief.copyWith(bedrooms: b, bathrooms: math.max(brief.floors, math.min(brief.bathrooms, b))),
  ];
  for (final o in options) {
    if (o.validate() == null && _search(o, 1).isNotEmpty) {
      return LayoutResult(const [], problem: 'These rooms do not fit comfortably in this size.', suggestion: o);
    }
  }
  return const LayoutResult([],
      problem: 'These rooms do not fit in this size. Try a larger size, fewer rooms or another floor.');
}

const _stairLen = 7.0, _balcony = 4.0;
double _half(double v) => (v * 2).roundToDouble() / 2;
double _halfDown(double v) => (v * 2 + 1e-6).floorToDouble() / 2;

/// One slice of a column.
class _Seg {
  _Seg(this.kind, this.min, this.ideal, this.max, {this.bed = -1, this.attached = false, this.common = false});
  final String kind; // bed, wet, kitchen, pooja, study, store, stair, parking
  final double min, ideal, max;
  final int bed;
  final bool attached, common;
}

class _Frame {
  _Frame(this.vertical, this.w, this.d, this.h, this.c1, this.p, this.stairInA);
  final bool vertical;
  final double w, d, h, c1, p;
  final bool stairInA;
  double get len => vertical ? d : w;
  double get cross => vertical ? w : d;
  double colWidth(bool a) => a ? c1 : cross - c1 - p;
}

class _Candidate {
  _Candidate(this.floors, this.quality, this.key);
  final List<List<Room>> floors;
  final double quality;
  final String key;
}

class _FloorNeed {
  _FloorNeed(this.level, this.beds, this.attached, this.commons);
  final int level, beds, attached, commons;
}

List<HomePlan> _search(Brief b, int count) {
  if (b.outline != null) return _searchOdd(b, count);
  final flat = b.isFlat;
  final maxW = _halfDown(b.width - (flat ? 0 : 2 * b.openSides));
  final maxD = _halfDown(b.depth - (flat ? 0 : b.openFront + b.openBack));
  final found = <String, (_Candidate, bool mirrored, double w, double d, bool yard, Score score)>{};

  void offer(List<List<Room>> plain, double quality, String kind, double w, double d, bool yard) {
    for (final mirrored in const [false, true]) {
      final floors = mirrored ? _mirror(plain, w) : plain;
      final s = _score(b, floors, w, d), key = '$mirrored/$kind';
      final old = found[key];
      if (old == null || s.total + quality > old.$6.total + old.$1.quality) {
        found[key] = (_Candidate(floors, quality, kind), mirrored, w, d, yard, s);
      }
    }
  }

  void run(bool yard) {
    final depths = <double>{
      if (!yard || b.openFront >= 16) maxD,
      if (yard && b.openFront < 16) _halfDown(maxD - (16 - b.openFront)),
      if (!flat)
        for (final k in const [0.85, 0.72, 0.6, 0.5]) _halfDown((yard ? math.min(maxD, b.depth - 16 - b.openBack) : maxD) * k),
    };
    for (final d in depths) {
      if (d < 18) continue;
      final widths = {maxW, if (!flat && !b.sharedLeft && !b.sharedRight) for (final k in const [.85, .7]) if (maxW * k >= 30) _halfDown(maxW * k)};
      for (final w in widths) {
        for (final (floors, kind) in familyHomes(b, w, d, porch: b.parking && !yard && !flat)) {
          offer(floors, 0, kind, w, d, yard);
        }
      }
      for (final f in _frames(b, maxW, d)) {
        for (final needs in _programs(b)) {
          final c = _fill(b, f, needs, porch: b.parking && !yard && !flat);
          if (c == null) continue;
          offer([for (final r in c.floors) _divide(b, r)], c.quality - 20, '${f.vertical}/${c.key}', maxW, d, yard);
        }
      }
    }
  }

  run(false);
  if (b.parking && !flat && found.isEmpty) run(true);

  final picked = _pick(found.values, count);
  return [
    for (final (i, p) in picked.indexed) _finish(b, p.$1.floors, p.$3, p.$4, p.$5, p.$6, 'Design ${i + 1}'),
  ];
}

/// The best few that differ from each other.
List<(_Candidate, bool, double, double, bool, Score)> _pick(Iterable<(_Candidate, bool, double, double, bool, Score)> found, int count) {
  final ranked = found.toList()
    ..sort((p, q) {
      final byScore = (q.$6.total + q.$1.quality).compareTo(p.$6.total + p.$1.quality);
      return byScore != 0 ? byScore : p.$1.key.compareTo(q.$1.key);
    });

  final picked = <(_Candidate, bool, double, double, bool, Score)>[];
  final top = ranked.isEmpty ? 0 : ranked.first.$6.total;
  // Good homes that differ a little come before weaker ones that differ more.
  for (final (minDistance, behind) in const [(0.22, 5), (0.12, 5), (0.22, 100), (0.1, 100)]) {
    for (final r in ranked) {
      if (picked.length >= count) break;
      if (r.$6.total < top - behind) continue;
      if (picked.contains(r)) continue;
      final turned = _mirror(r.$1.floors, r.$3);
      if (picked.every((p) => [r.$1.floors, turned].every((o) => _difference(p.$1.floors, o, math.max(r.$3, p.$3), math.max(r.$4, p.$4)) > minDistance))) {
        picked.add(r);
      }
    }
  }
  picked.sort((p, q) => q.$6.total.compareTo(p.$6.total));
  return picked;
}

/// Homes for a plot that is not a rectangle. Layouts are tried in many places
/// on it, and rooms that reach over a slanted side or a missing corner are cut
/// back, so the house steps along the edge of the plot.
List<HomePlan> _searchOdd(Brief b, int count) {
  final found = <String, (_Candidate, bool, double, double, bool, Score)>{};
  final room = math.max(plotArea(b), 1.0);

  void offer(List<List<Room>> plain, double quality, String kind, (double, double, double, double) place, bool yard) {
    final (x, y, w, d) = place;
    for (final mirrored in const [false, true]) {
      final floors = <List<Room>>[];
      var whole = true;
      for (final f in mirrored ? _mirror(plain, w) : plain) {
        final cut = cutToPlot(b, [for (final r in f) Room(r.id, r.type, r.x + x, r.y + y, r.w, r.d, owner: r.owner, side: r.side)]);
        if (cut == null) break;
        if (cut.length != f.length || cut.indexed.any((e) => e.$2.w != f[e.$1].w || e.$2.d != f[e.$1].d)) whole = false;
        floors.add(cut);
      }
      if (floors.length != plain.length || yard && carSpot(b, floors.first) == null) continue;
      final used = floors.first.fold(0.0, (s, r) => s + r.area) / room;
      final s = _score(b, floors, w, d, x, y), q = quality + math.min(used, .7) * 16, key = '$mirrored/$kind/${(x / 6).round()}/${(y / 8).round()}';
      final old = found[key];
      if (old != null && s.total + q <= old.$6.total + old.$1.quality) continue;
      // What is left must still be a home: every room within reach and lit.
      if (!whole && !floors.indexed.every((e) => _sound(b, e.$1, e.$2))) continue;
      found[key] = (_Candidate(floors, q, kind), mirrored, w, d, yard, s);
    }
  }

  void run(bool yard) {
    for (final (i, place) in housePlaces(b, front: yard ? 16 : 0, most: 24).indexed) {
      if (i >= 10 && found.length >= 20) break;
      for (final (floors, kind) in familyHomes(b, place.$3, place.$4, porch: b.parking && !yard && !b.isFlat)) {
        offer(floors, 0, kind, place, yard);
      }
    }
    if (found.isNotEmpty) return;
    for (final place in housePlaces(b, whole: true, front: yard ? 16 : 0, most: 3)) {
      for (final f in _frames(b, place.$3, place.$4)) {
        for (final needs in _programs(b)) {
          final c = _fill(b, f, needs, porch: b.parking && !yard && !b.isFlat);
          if (c != null) offer([for (final r in c.floors) _divide(b, r)], c.quality - 20, '${f.vertical}/${c.key}', place, yard);
        }
      }
    }
  }

  run(false);
  if (b.parking && !b.isFlat && found.isEmpty) run(true);

  return [
    for (final (i, p) in _pick(found.values, count).indexed) _finishAt(b, p.$1.floors, p.$5, p.$6, 'Design ${i + 1}'),
  ];
}

bool _sound(Brief b, int level, List<Room> rooms) {
  final f = FloorPlan(level, rooms);
  buildWalls(f, b);
  if (!allReachable(f)) return false;
  if (level == 0 && !f.walls.any((w) => w.openings.any((o) => o.kind == OpeningKind.entrance))) return false;
  bool lit(Room r) => f.walls.any((w) => (w.a == r.id || w.b == r.id) && w.openings.any((o) => o.kind == OpeningKind.window || o.kind == OpeningKind.slider));
  return rooms.every((r) => r.type != RoomType.bedroom && r.type != RoomType.living && r.type != RoomType.kitchen || lit(r));
}

/// Gives the dining its own room and the kitchen a utility, where they fit.
List<Room> _divide(Brief b, List<Room> rooms) {
  final out = [...rooms];
  final live = out.where((r) => r.type == RoomType.living).firstOrNull, hall = out.where((r) => r.type == RoomType.passage).firstOrNull;
  if (live != null && hall != null && live.w >= 9 && live.w <= 16 && live.d >= 18.5 && hall.front == live.y) {
    final deep = math.min(10.0, _half(live.d - 10));
    out
      ..remove(live)
      ..add(Room(live.id, live.type, live.x, live.y + deep, live.w, live.d - deep))
      ..add(Room('${live.id}d', RoomType.dining, live.x, live.y, live.w, deep));
  } else if (live != null && hall != null && live.d >= 9 && live.d <= 16 && live.w >= 18.5 && hall.x == live.right) {
    final wide = math.min(10.0, _half(live.w - 10));
    out
      ..remove(live)
      ..add(Room(live.id, live.type, live.x, live.y, live.w - wide, live.d))
      ..add(Room('${live.id}d', RoomType.dining, live.right - wide, live.y, wide, live.d));
  }
  final k = out.where((r) => r.type == RoomType.kitchen).firstOrNull;
  if (k != null) {
    final hubs = out.where((r) => const {RoomType.dining, RoomType.living, RoomType.passage}.contains(r.type)).toList();
    for (final cut in const [4.5, 4.0]) {
      // Off the end that leaves the kitchen its way in and an outer wall.
      final parts = [
        if (k.d - cut >= 7) (Room(k.id, k.type, k.x, k.y + cut, k.w, k.d - cut), Room('${k.id}u', RoomType.utility, k.x, k.y, k.w, cut)),
        if (k.w - cut >= 7) (Room(k.id, k.type, k.x + cut, k.y, k.w - cut, k.d), Room('${k.id}u', RoomType.utility, k.x, k.y, cut, k.d)),
        if (k.w - cut >= 7) (Room(k.id, k.type, k.x, k.y, k.w - cut, k.d), Room('${k.id}u', RoomType.utility, k.right - cut, k.y, cut, k.d)),
      ];
      final fine = parts.where((p) => p.$1.area >= 60 && hubs.any((h) => touch(h, p.$1, 3.5))).firstOrNull;
      if (fine == null) continue;
      out
        ..remove(k)
        ..addAll([fine.$1, fine.$2]);
      break;
    }
  }
  return out;
}

Iterable<_Frame> _frames(Brief b, double w, double d) sync* {
  for (final vertical in const [true, false]) {
    final len = vertical ? d : w, cross = vertical ? w : d;
    if (cross > 60) continue;
    for (final p in [if (len * cross > 700) 4.0, 3.5]) {
      final splits = <double>{0, cross - p};
      if (cross - p >= 14) {
        for (final k in const [0.3, 0.38, 0.45, 0.5, 0.55, 0.62, 0.7]) {
          splits.add(_half((cross - p) * k));
        }
      }
      for (final h in <double>{for (final v in const [10.0, 12.0, 14.0, 16.0, 18.5, 21.0]) v}) {
        if (len - h < 8) continue;
        for (final c1 in splits) {
          final other = cross - p - c1;
          if ((c1 > 0 && c1 < 4.5) || (other > 0 && other < 4.5)) continue;
          if (b.floors == 1) {
            yield _Frame(vertical, w, d, h, c1, p, true);
          } else {
            if (c1 >= 10) yield _Frame(vertical, w, d, h, c1, p, true);
            if (other >= 10) yield _Frame(vertical, w, d, h, c1, p, false);
          }
        }
      }
    }
  }
}

/// Ways to share bedrooms and bathrooms between the floors.
List<List<_FloorNeed>> _programs(Brief b) {
  final n = b.floors, out = <List<_FloorNeed>>[];
  final base = b.bedrooms ~/ n;
  for (final ground in n == 1 ? {b.bedrooms} : {base, math.max(0, base - 1)}) {
    final beds = List.filled(n, 0)..[0] = ground;
    for (var left = b.bedrooms - ground, f = 1; left > 0; left--) {
      beds[f]++;
      f = f == n - 1 ? 1 : f + 1;
    }
    final commons = List.filled(n, 1), attached = List.filled(n, 0);
    var left = b.bathrooms - n;
    for (var pass = 0; left > 0 && pass < 9; pass++) {
      for (var f = n - 1; f >= 0 && left > 0; f--) {
        if (attached[f] < beds[f]) {
          attached[f]++;
          left--;
        }
      }
    }
    if (left > 0) continue;
    out.add([for (var f = 0; f < n; f++) _FloorNeed(f, beds[f], attached[f], commons[f])]);
  }
  return out;
}

_Candidate? _fill(Brief b, _Frame f, List<_FloorNeed> needs, {required bool porch}) {
  final floors = <List<Room>>[];
  var quality = 0.0;
  final key = StringBuffer();
  for (final need in needs) {
    (List<Room>, double, String)? best;
    void consider((List<Room>, double, String)? r) {
      if (r != null && (best == null || r.$2 > best!.$2)) best = r;
    }

    if (need.level == 0) {
      if (porch && f.vertical) {
        consider(_floor(b, f, need, side: 'parking'));
      } else {
        consider(_floor(b, f, need, porchInColumn: porch));
        consider(_floor(b, f, need, side: 'kitchen', porchInColumn: porch));
      }
    } else {
      consider(_floor(b, f, need));
      if (need.beds > need.attached) consider(_floor(b, f, need, side: 'bed'));
    }
    if (best == null) return null;
    floors.add(best!.$1);
    quality += best!.$2;
    key.write('${best!.$3}|');
  }
  return _Candidate(floors, quality / needs.length, key.toString());
}

(List<Room>, double, String)? _floor(Brief b, _Frame f, _FloorNeed need, {String side = '', bool porchInColumn = false}) {
  final ground = need.level == 0, id = 'f${need.level}';

  // ---- Head: the living room must open onto the passage.
  var sideWidth = 0.0;
  if (side.isNotEmpty) {
    final (lo, ideal) = switch (side) { 'parking' => (9.0, 11.0), 'kitchen' => (7.0, 8.5), _ => (9.5, 12.0) };
    sideWidth = math.min(f.c1, _half(ideal));
    if (sideWidth < lo || f.cross - sideWidth < 10) return null;
    if (side == 'parking' && f.h < 15) return null;
  }
  final liveCross = f.cross - sideWidth;
  final liveFrontDepth = f.vertical ? f.h : liveCross; // depth from the front
  // Tight plots go without a balcony rather than without a layout.
  final hasBalcony = (!ground || b.isFlat) && liveFrontDepth >= 9.5 + _balcony;
  final liveArea = f.h * liveCross - (hasBalcony ? _balcony * (f.vertical ? liveCross : f.h) : 0);
  if (liveArea < (ground ? 110 : 80)) return null;

  final headBed = side == 'bed';
  final beds = need.beds - (headBed ? 1 : 0);
  final needKitchen = ground && side != 'kitchen';
  final colLen = f.len - f.h;
  (List<Room>, double, String)? best;

  // ---- Columns: try every split of the rooms between the two sides.
  final units = beds + (needKitchen ? 1 : 0) + 1; // the last unit is a loose bath/pooja
  for (var mask = 0; mask < (1 << units); mask++) {
    for (var commonAt = -1; commonAt < beds; commonAt++) {
      for (final wetFirst in const [false, true]) {
        final segs = {true: <_Seg>[], false: <_Seg>[]};
        if (b.floors > 1) segs[f.stairInA]!.add(_Seg('stair', _stairLen, _stairLen, _stairLen));
        var unit = 0, poojaPlaced = !(b.pooja && ground);
        bool col() => (mask >> unit++) & 1 == 0;

        if (needKitchen) {
          final a = col(), cw = f.colWidth(a);
          if (cw < 6.5) continue;
          segs[a]!.add(_Seg('kitchen', math.max(6.5, 52 / cw), math.max(7.5, 85 / cw), math.max(9, 130 / cw)));
        }
        var ok = true;
        final bedSegs = {true: <_Seg>[], false: <_Seg>[]};
        for (var i = 0; i < beds; i++) {
          final a = col(), cw = f.colWidth(a);
          if (cw < 9) {
            ok = false;
            break;
          }
          final target = i == 0 ? 160.0 : 130.0;
          final bed = _Seg('bed', math.max(9, 90 / cw), math.max(10, target / cw), math.max(12, 215 / cw), bed: i);
          final attached = i < need.attached, common = commonAt == i;
          final wet = <_Seg>[];
          if (cw >= 10 && (attached || common)) {
            if (attached && !common && !poojaPlaced) poojaPlaced = true;
            wet.add(_Seg('wet', 4.5, 5, 6, bed: i, attached: attached, common: common));
          } else {
            if (attached) wet.add(_Seg('wet', 4.5, 5, 6, bed: i, attached: true));
            if (common) wet.add(_Seg('wet', 4.5, 5, 6, common: true));
          }
          bedSegs[a]!.addAll(wetFirst ? [...wet.reversed, bed] : [bed, ...wet]);
        }
        if (!ok) continue;
        final looseCol = col();
        if (commonAt == -1) {
          final cw = f.colWidth(looseCol);
          if (cw < 4.5) continue;
          final pairPooja = !poojaPlaced && cw >= 9;
          if (pairPooja) poojaPlaced = true;
          segs[looseCol]!.add(_Seg('wet', 4.5, 5, 6.5, common: true));
        } else if (looseCol && poojaPlaced) {
          continue; // nothing loose to place: skip the duplicate
        }
        if (!poojaPlaced) {
          if (f.colWidth(looseCol) < 4) continue;
          segs[looseCol]!.add(_Seg('pooja', 4, 4.5, 6));
        }
        for (final a in const [true, false]) {
          segs[a]!.addAll(bedSegs[a]!);
        }
        if (porchInColumn) {
          if (f.colWidth(false) < 15) continue;
          segs[false]!.add(_Seg('parking', 9, 10, 12));
        }

        final rooms = <Room>[];
        var n = 0, fillers = 0;
        Room emit(RoomType t, double m, double c, double ml, double cl, {String? owner, String? rid}) {
          final r = f.vertical
              ? Room(rid ?? '$id-${n++}', t, c, f.d - m - ml, cl, ml, owner: owner)
              : Room(rid ?? '$id-${n++}', t, m, c, ml, cl, owner: owner);
          rooms.add(r);
          return r;
        }

        // Head rooms.
        final live = emit(ground ? RoomType.living : RoomType.lounge, 0, sideWidth, f.h, liveCross);
        if (side.isNotEmpty) {
          emit(switch (side) { 'parking' => RoomType.parking, 'kitchen' => RoomType.kitchen, _ => RoomType.bedroom },
              0, 0, f.h, sideWidth);
        }
        if (hasBalcony) {
          live.d -= _balcony;
          rooms.add(Room('$id-${n++}', RoomType.balcony, live.x, live.y + live.d, live.w, _balcony));
        }
        // A balcony must not cut the passage off from the living room.
        if (!touch(live, emit(RoomType.passage, f.h, f.c1, colLen, f.p))) continue;

        for (final a in const [true, false]) {
          final cw = f.colWidth(a);
          if (cw <= 0) {
            if (segs[a]!.isNotEmpty) ok = false;
            continue;
          }
          final list = segs[a]!;
          var sizes = _fit(list, colLen);
          while (sizes == null && list.fold(0.0, (s, e) => s + e.max) < colLen && fillers < 2) {
            fillers++;
            final roomy = cw >= 7 && colLen - list.fold(0.0, (s, e) => s + e.ideal) >= 7;
            final at = list.isNotEmpty && list.last.kind == 'parking' ? list.length - 1 : list.length;
            list.insert(at, roomy ? _Seg('study', 7, 9, math.max(10, 150 / cw)) : _Seg('store', 3.5, 5, 7));
            sizes = _fit(list, colLen);
          }
          if (sizes == null) {
            ok = false;
            break;
          }
          final c0 = a ? 0.0 : f.c1 + f.p;
          var m = f.h;
          for (final (i, s) in list.indexed) {
            final ml = sizes[i];
            if (s.kind == 'wet') {
              final owner = s.bed >= 0 ? '$id-bed${s.bed}' : null;
              // The outer cell opens into the bedroom, the inner one onto the passage.
              if (cw >= 10 && owner != null) {
                final inner = _half(math.min(cw / 2, 7)), outer = cw - inner;
                final (outerC, innerC) = a ? (c0, c0 + outer) : (c0 + inner, c0);
                emit(s.attached ? RoomType.bath : RoomType.dressing, m, outerC, ml, outer, owner: owner);
                final RoomType innerType;
                if (s.common) {
                  innerType = RoomType.bath;
                } else if (b.pooja && ground && !rooms.any((r) => r.type == RoomType.pooja) && !list.any((e) => e.kind == 'pooja')) {
                  innerType = RoomType.pooja;
                } else {
                  innerType = RoomType.store;
                }
                emit(innerType, m, innerC, ml, inner);
              } else if (cw >= 9 && owner == null) {
                // Nothing on the far side can reach an outer cell, so split along the passage.
                final wantsPooja = b.pooja && ground && !segs.values.any((l) => l.any((e) => e.kind == 'pooja'));
                emit(RoomType.bath, m, c0, ml, cw);
                if (wantsPooja && !rooms.any((r) => r.type == RoomType.pooja)) ok = false;
              } else {
                emit(RoomType.bath, m, c0, ml, cw, owner: s.attached ? owner : null);
              }
            } else {
              final t = switch (s.kind) {
                'bed' => RoomType.bedroom, 'kitchen' => RoomType.kitchen, 'pooja' => RoomType.pooja,
                'study' => RoomType.study, 'stair' => RoomType.stair, 'parking' => RoomType.parking,
                _ => RoomType.store,
              };
              emit(t, m, c0, ml, cw, rid: s.kind == 'bed' ? '$id-bed${s.bed}' : null);
            }
            m += ml;
          }
        }
        if (!ok) continue;
        if (b.pooja && ground && !rooms.any((r) => r.type == RoomType.pooja)) continue;

        final q = _floorQuality(rooms) - fillers * 5;
        if (best == null || q > best.$2) {
          final order = [for (final a in const [true, false]) segs[a]!.map((s) => s.kind[0]).join()].join('-');
          best = (rooms, q, '$side:$order');
        }
      }
    }
  }
  return best;
}

/// Stretches the slices to fill [len] exactly, on a 6-inch grid.
List<double>? _fit(List<_Seg> s, double len) {
  double sum(double Function(_Seg) g) => s.fold(0.0, (t, e) => t + g(e));
  final lo = sum((e) => e.min), mid = sum((e) => e.ideal), hi = sum((e) => e.max);
  if (s.isEmpty || lo > len || hi < len) return null;
  final raw = [
    for (final e in s)
      if (mid >= len)
        mid == lo ? e.min : e.min + (e.ideal - e.min) * (len - lo) / (mid - lo)
      else
        e.ideal + (e.max - e.ideal) * (len - mid) / (hi - mid),
  ];
  final out = <double>[];
  var at = 0.0, exact = 0.0;
  for (final r in raw) {
    exact += r;
    final next = _half(exact);
    out.add(next - at);
    at = next;
  }
  return out;
}

const _targets = {
  RoomType.living: 200.0, RoomType.lounge: 160.0, RoomType.kitchen: 90.0, RoomType.bedroom: 140.0,
  RoomType.bath: 40.0, RoomType.study: 90.0, RoomType.pooja: 28.0, RoomType.store: 25.0,
  RoomType.dining: 110.0, RoomType.utility: 32.0, RoomType.sitout: 60.0, RoomType.dressing: 35.0, RoomType.parking: 170.0, RoomType.balcony: 60.0,
};

/// How much larger than usual the rooms can be on this plot, 1 to 1.7.
double roominess(Brief b) {
  final each = b.outline != null ? plotArea(b) * .85 : b.isFlat ? b.width * b.depth : (b.width - 2 * b.openSides) * (b.depth - b.openFront - b.openBack);
  final need = 420 + 270 * b.bedrooms + 45 * b.bathrooms + (b.parking ? 170 : 0) + 110 * (b.floors - 1);
  return (each * b.floors / need * .85).clamp(1.0, 1.7).toDouble();
}

/// How well sized and proportioned a room is, 0..1.
double fitness(Room r, [double roomy = 1]) {
  final target = _targets[r.type];
  if (target == null) return 1;
  final k = r.area / (r.type.habitable || r.type == RoomType.dining ? target * roomy : target);
  final size = k < 1 ? k : math.max(0.4, 1 - (k - 1.3).clamp(0, 9) * 0.45);
  final aspect = math.max(r.w, r.d) / math.min(r.w, r.d);
  final limit = r.type == RoomType.sitout ? 4.0 : r.type == RoomType.utility || r.type == RoomType.bath || r.type == RoomType.balcony || r.type == RoomType.dressing ? 2.2 : 1.6;
  final shape = r.type.openAir ? 1.0 : (1 - (aspect - limit).clamp(0, 2) * 0.5).toDouble();
  return size * shape;
}

double _floorQuality(List<Room> rooms) {
  var sum = 0.0, weight = 0.0;
  for (final r in rooms) {
    if (r.type == RoomType.passage || r.type == RoomType.stair) continue;
    final w = r.type.habitable ? 2.0 : 1.0;
    sum += fitness(r) * w;
    weight += w;
  }
  return sum / weight * 20;
}

List<List<Room>> _mirror(List<List<Room>> floors, double w) => [
      for (final f in floors)
        [for (final r in f) Room(r.id, r.type, w - r.x - r.w, r.y, r.w, r.d, owner: r.owner, side: r.side == null ? null : r.side!.isOdd ? 4 - r.side! : r.side)],
    ];

/// Share of the building where two plans put a different kind of room.
double _difference(List<List<Room>> a, List<List<Room>> b, double w, double d) {
  var differ = 0, all = 0;
  RoomType? at(List<Room> rooms, double x, double y) {
    for (final r in rooms) {
      if (x >= r.x && x < r.right && y >= r.y && y < r.front) return r.type;
    }
    return null;
  }

  for (var f = 0; f < a.length; f++) {
    for (var i = 0; i < 12; i++) {
      for (var j = 0; j < 12; j++) {
        final x = (i + .5) / 12 * w, y = (j + .5) / 12 * d;
        all++;
        if (at(a[f], x, y) != at(b[f], x, y)) differ++;
      }
    }
  }
  return differ / all;
}

/// Compass bearing (0 = north, clockwise) of a point seen from the centre.
double bearingOf(double dx, double dy, Facing facing) {
  // The top of the drawing points away from the road.
  final onPaper = math.atan2(dx, -dy) * 180 / math.pi;
  return (facing.degrees + 180 + onPaper + 720) % 360;
}

/// Preferred bearings for each room in common Vastu guidance.
const _vastuBest = {
  RoomType.kitchen: [135.0, 315.0], RoomType.pooja: [45.0], RoomType.living: [45.0, 0.0, 90.0],
  RoomType.bath: [315.0, 270.0, 180.0], RoomType.dining: [270.0, 90.0], RoomType.stair: [225.0, 180.0, 270.0],
};

double _angleGap(double a, double b) => ((a - b + 540) % 360 - 180).abs();

/// [x0] and [y0] are where the building starts when the rooms are placed on the plot.
Score _score(Brief b, List<List<Room>> floors, double w, double d, [double x0 = 0, double y0 = 0]) {
  var fit = 0.0, fitWeight = 0.0, lit = 0.0, litWeight = 0.0, moving = 0.0, total = 0.0;
  var vastu = 0.0, vastuWeight = 0.0;
  final roomy = roominess(b);
  for (final rooms in floors) {
    Room? master;
    for (final r in rooms) {
      if (r.type == RoomType.bedroom && (master == null || r.area > master.area)) master = r;
    }
    for (final r in rooms) {
      total += r.area;
      if (r.type == RoomType.passage) moving += r.area;
      if (r.type != RoomType.passage && r.type != RoomType.stair) {
        final k = r.type.habitable ? 2.0 : 1.0;
        fit += fitness(r, roomy) * k;
        fitWeight += k;
      }
      if (r.type.habitable) {
        final sides = b.outline != null ? (looksOut(rooms, r) ? 1 : 0) : [r.x <= 0 && !b.noWindowsLeft, r.right >= w && !b.noWindowsRight, r.y <= 0, r.front >= d].where((e) => e).length;
        final viaBalcony = rooms.any((o) => o.type.openAir && o.y == r.front && o.x < r.right && o.right > r.x);
        lit += (sides + (viaBalcony ? 1 : 0)) >= 2 ? 1 : (sides + (viaBalcony ? 1 : 0)) == 1 ? 0.8 : 0;
        litWeight++;
      }
      final want = r == master ? const [225.0] : _vastuBest[r.type];
      if (want != null) {
        final dx = (r.cx - x0 - w / 2) / w, dy = (r.cy - y0 - d / 2) / d;
        final gap = want.map((e) => _angleGap(bearingOf(dx, dy, b.facing), e)).reduce(math.min);
        final k = r.type == RoomType.kitchen || r.type == RoomType.pooja || r == master ? 2.0 : 1.0;
        vastu += (1 - (gap / 135).clamp(0, 1)) * k;
        vastuWeight += k;
      }
    }
  }
  final space = fitWeight == 0 ? 0.0 : 100 * fit / fitWeight, light = litWeight == 0 ? 0.0 : 100 * lit / litWeight;
  final short = (100 - 100 * (moving / math.max(total, 1) - 0.06).clamp(0, 1) * 3).clamp(0, 100).toDouble();
  final flow = short * .3 + familyScore(b, floors, x0, y0, w, d) * .7;
  final v = vastuWeight == 0 ? 0.0 : 100 * vastu / vastuWeight;
  // Dark bedrooms and living rooms are only offered when nothing better fits.
  final dark = (b.noWindowsLeft || b.noWindowsRight) ? (100 - light) * .5 : 0.0;
  final sum = -dark + (b.vastu ? space * .3 + light * .15 + flow * .35 + v * .2 : space * .38 + light * .2 + flow * .42);
  return Score(space: space.round(), light: light.round(), flow: flow.round(), vastu: v.round(), total: math.max(0, sum.round()));
}

/// Scores a plan again after its rooms were changed by hand.
Score rescore(HomePlan p) => _score(p.brief, [
      for (final f in p.floors) [for (final r in f.rooms) Room(r.id, r.type, r.x - p.bx, r.y - p.by, r.w, r.d, owner: r.owner)],
    ], p.bw, p.bd);

HomePlan _finish(Brief b, List<List<Room>> floors, double w, double d, bool yard, Score score, String title) {
  // Spare depth becomes front garden, or a driveway when the car stays outside.
  final bx = b.isFlat ? 0.0 : _half((b.width - w) / 2);
  final by = b.isFlat ? 0.0 : _half(b.openBack);
  return HomePlan(b, _furnished(b, floors, bx, by), score, title, bx: bx, by: by, bw: w, bd: d, carInYard: yard);
}

/// The same for rooms that already stand in their place on the plot.
HomePlan _finishAt(Brief b, List<List<Room>> floors, bool yard, Score score, String title) {
  final all = [for (final f in floors) ...f];
  final x0 = all.map((r) => r.x).reduce(math.min), y0 = all.map((r) => r.y).reduce(math.min);
  final x1 = all.map((r) => r.right).reduce(math.max), y1 = all.map((r) => r.front).reduce(math.max);
  return HomePlan(b, _furnished(b, floors, 0, 0), score, title, bx: x0, by: y0, bw: x1 - x0, bd: y1 - y0, carInYard: yard);
}

List<FloorPlan> _furnished(Brief b, List<List<Room>> floors, double bx, double by) {
  final out = <FloorPlan>[];
  for (final (level, rooms) in floors.indexed) {
    final moved = [for (final r in rooms) Room(r.id, r.type, r.x + bx, r.y + by, r.w, r.d, owner: r.owner, side: r.side)];
    nameRooms(moved);
    final floor = FloorPlan(level, moved);
    buildWalls(floor, b);
    furnish(floor);
    out.add(floor);
  }
  return out;
}

void nameRooms(List<Room> rooms) {
  final beds = rooms.where((r) => r.type == RoomType.bedroom).toList()
    ..sort((p, q) {
      int own(Room r) => rooms.any((o) => o.owner == r.id && o.type == RoomType.bath) ? 1 : 0;
      final byBath = own(q).compareTo(own(p));
      return byBath != 0 ? byBath : q.area.compareTo(p.area);
    });
  for (final (i, r) in beds.indexed) {
    r.name = i == 0 && beds.length > 1 ? 'Master bedroom' : beds.length <= 2 ? 'Bedroom' : 'Bedroom ${i + 1}';
  }
  var studies = 0;
  for (final r in rooms) {
    if (r.type == RoomType.bedroom) continue;
    r.name = switch (r.type) {
      RoomType.living => !rooms.any((o) => o.type == RoomType.dining) && r.area >= 200 ? 'Living & dining' : 'Living',
      RoomType.bath => r.owner == null ? 'Common bath' : 'Attached bath',
      RoomType.study when studies++ > 0 => 'Multipurpose room',
      RoomType.passage => r.area < 45 ? 'Lobby' : 'Passage',
      RoomType.balcony => r.w >= 9 && r.d >= 9 ? 'Open terrace' : 'Balcony',
      RoomType.pooja => 'Pooja',
      _ => r.type.label,
    };
  }
}
