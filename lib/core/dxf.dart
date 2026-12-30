/// The plan as a DXF drawing, which AutoCAD and every other CAD program opens.
///
/// Lengths are in millimetres, as Indian architects draw. Floors stand side by
/// side, with walls, doors, windows, furniture and names on layers of their own.
library;

import 'dart:math' as math;

import 'models.dart';
import 'plot.dart';

const _mm = 304.8, _outer = .75, _inner = .375;

String toDxf(HomePlan plan) {
  final out = StringBuffer();
  void put(int code, Object value) => out.write('$code\n$value\n');
  String mm(double feet) => (feet * _mm).toStringAsFixed(1);

  put(0, 'SECTION');
  put(2, 'HEADER');
  put(9, r'$ACADVER');
  put(1, 'AC1009');
  put(9, r'$INSUNITS');
  put(70, 4);
  put(0, 'ENDSEC');
  put(0, 'SECTION');
  put(2, 'TABLES');
  put(0, 'TABLE');
  put(2, 'LAYER');
  const layers = {'PLOT': 3, 'WALLS': 7, 'DOORS': 30, 'WINDOWS': 5, 'STAIRS': 8, 'FURNITURE': 9, 'TEXT': 2, 'DIMENSIONS': 1};
  put(70, layers.length);
  for (final MapEntry(key: name, value: colour) in layers.entries) {
    put(0, 'LAYER');
    put(2, name);
    put(70, 0);
    put(62, colour);
    put(6, 'CONTINUOUS');
  }
  put(0, 'ENDTAB');
  put(0, 'ENDSEC');
  put(0, 'SECTION');
  put(2, 'ENTITIES');

  final b = plan.brief;
  for (final f in plan.floors) {
    final shift = f.level * (b.width + 15);
    // CAD heights grow upwards, the plan's grow towards the road.
    double y(double v) => b.depth - v;
    void line(String layer, double x0, double y0, double x1, double y1) {
      put(0, 'LINE');
      put(8, layer);
      put(10, mm(x0 + shift));
      put(20, mm(y(y0)));
      put(11, mm(x1 + shift));
      put(21, mm(y(y1)));
    }

    void shape(String layer, List<Corner> corners) {
      put(0, 'POLYLINE');
      put(8, layer);
      put(66, 1);
      put(70, 1);
      for (final (px, py) in corners) {
        put(0, 'VERTEX');
        put(8, layer);
        put(10, mm(px + shift));
        put(20, mm(y(py)));
      }
      put(0, 'SEQEND');
    }

    void box(String layer, double x0, double y0, double x1, double y1) => shape(layer, [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]);
    void text(String layer, String words, double cx, double cy, double high, {double turn = 0}) {
      put(0, 'TEXT');
      put(8, layer);
      put(10, mm(cx + shift));
      put(20, mm(y(cy)));
      put(40, mm(high));
      // Old drawings know plain letters only.
      put(1, words.replaceAll('×', 'x').replaceAll(RegExp(r'[^\x20-\x7E]'), ''));
      if (turn != 0) put(50, turn);
      put(72, 1);
      put(11, mm(cx + shift));
      put(21, mm(y(cy)));
    }

    shape('PLOT', b.outline ?? [(0, 0), (b.width, 0), (b.width, b.depth), (0, b.depth)]);
    text('TEXT', f.level == 0 ? 'GROUND FLOOR' : 'FLOOR ${f.level}', b.width / 2, b.depth + 5, 1);
    if (f.level == 0) text('TEXT', 'ROAD (${b.facing.label.toUpperCase()})', b.width / 2, b.depth + 2, .8);

    for (final w in f.walls) {
      final half = (w.kind == WallKind.rail ? .15 : w.kind == WallKind.external ? _outer : _inner) / 2;
      // A point [s] along the wall and [o] beside its middle.
      Corner at(double s, double o) => w.vertical ? (w.at + o, w.from + s) : (w.from + s, w.at + o);
      void block(String layer, double s, double e, double h) {
        final (x0, y0) = at(s, -h);
        final (x1, y1) = at(e, h);
        box(layer, x0, y0, x1, y1);
      }

      var from = -half;
      for (final o in [...w.openings]..sort((p, q) => p.from.compareTo(q.from))) {
        if (o.from > from) block('WALLS', from, o.from, half);
        from = o.to;
        switch (o.kind) {
          case OpeningKind.window || OpeningKind.slider:
            block('WINDOWS', o.from, o.to, half);
            final (x0, y0) = at(o.from, 0);
            final (x1, y1) = at(o.to, 0);
            line('WINDOWS', x0, y0, x1, y1);
          case OpeningKind.door || OpeningKind.entrance:
            // The leaf stands open into the room, with the arc it swings along.
            final into = _outside(f, w.b) || (!_outside(f, w.a) && w.a != f.heart?.id) ? -1 : 1;
            final (hx, hy) = at(o.from, 0);
            final (tx, ty) = at(o.from, o.width * into);
            final (cx, cy) = at(o.to, 0);
            line('DOORS', hx, hy, tx, ty);
            double angle(double px, double py) => (math.atan2(-(py - hy), px - hx) * 180 / math.pi) % 360;
            final a = angle(tx, ty), c = angle(cx, cy), forward = (c - a) % 360 < 180;
            put(0, 'ARC');
            put(8, 'DOORS');
            put(10, mm(hx + shift));
            put(20, mm(y(hy)));
            put(40, mm(o.width));
            put(50, (forward ? a : c).toStringAsFixed(1));
            put(51, (forward ? c : a).toStringAsFixed(1));
          case OpeningKind.archway:
            break;
        }
      }
      if (from < w.length + half) block('WALLS', from, w.length + half, half);
    }

    for (final r in f.rooms) {
      final small = math.min(r.w, r.d) < 6 ? .4 : .6;
      text('TEXT', r.name.toUpperCase(), r.cx, r.cy, small);
      text('DIMENSIONS', '${_ftin(r.w - .5)} x ${_ftin(r.d - .5)}', r.cx, r.cy + small * 1.7, small * .8);
      if (r.type == RoomType.stair) {
        final long = r.d >= r.w, n = ((long ? r.d : r.w) / .85).floor();
        for (var i = 1; i < n; i++) {
          final s = i * (long ? r.d : r.w) / n;
          long ? line('STAIRS', r.x, r.y + s, r.right, r.y + s) : line('STAIRS', r.x + s, r.y, r.x + s, r.front);
        }
      }
    }
    for (final i in f.furniture) {
      box('FURNITURE', i.x - i.spanX / 2, i.y - i.spanY / 2, i.x + i.spanX / 2, i.y + i.spanY / 2);
    }
    if (f.rooms.isNotEmpty) {
      final x0 = f.rooms.map((r) => r.x).reduce(math.min), x1 = f.rooms.map((r) => r.right).reduce(math.max);
      final y0 = f.rooms.map((r) => r.y).reduce(math.min), y1 = f.rooms.map((r) => r.front).reduce(math.max);
      line('DIMENSIONS', x0, y0 - 2, x1, y0 - 2);
      line('DIMENSIONS', x0, y0 - 2.5, x0, y0 - 1);
      line('DIMENSIONS', x1, y0 - 2.5, x1, y0 - 1);
      text('DIMENSIONS', _ftin(x1 - x0), (x0 + x1) / 2, y0 - 2.4, .8);
      line('DIMENSIONS', x0 - 2, y0, x0 - 2, y1);
      line('DIMENSIONS', x0 - 2.5, y0, x0 - 1, y0);
      line('DIMENSIONS', x0 - 2.5, y1, x0 - 1, y1);
      text('DIMENSIONS', _ftin(y1 - y0), x0 - 2.4, (y0 + y1) / 2, .8, turn: 90);
    }
  }
  put(0, 'ENDSEC');
  put(0, 'EOF');
  return out.toString();
}

/// Whether the space on one side of a wall is open air.
bool _outside(FloorPlan f, String? id) => id == null || (f.room(id)?.type.openAir ?? true);

String _ftin(double feet) {
  final inches = (feet * 12).round();
  return inches % 12 == 0 ? "${inches ~/ 12}'" : "${inches ~/ 12}'${inches % 12}\"";
}
