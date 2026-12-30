import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/plot.dart';
import 'theme.dart';

const _fills = {
  RoomType.living: Color(0xFFFFF6E0), RoomType.lounge: Color(0xFFFFF6E0), RoomType.bedroom: Color(0xFFE8F0F8),
  RoomType.kitchen: Color(0xFFFCE9DF), RoomType.bath: Color(0xFFDDF0F0), RoomType.passage: Color(0xFFF7F7F5),
  RoomType.stair: Color(0xFFECECEC), RoomType.parking: Color(0xFFE6E6E1), RoomType.balcony: Color(0xFFE6F0DE),
  RoomType.pooja: Color(0xFFFFE9B8), RoomType.study: Color(0xFFEDE8F5), RoomType.dressing: Color(0xFFF0EAF2),
  RoomType.store: Color(0xFFEFEDE8), RoomType.dining: Color(0xFFFFF1D2), RoomType.utility: Color(0xFFE2ECEC),
  RoomType.sitout: Color(0xFFEDE3D6),
};

/// Draws one floor to scale. [detailed] adds furniture, labels and dimensions.
class PlanPainter extends CustomPainter {
  PlanPainter(this.plan, this.level, {this.detailed = true, this.named = true, this.unit = Unit.ft});
  final HomePlan plan;
  final int level;
  final bool detailed, named;
  final Unit unit;

  /// Where the plot's top left corner lands, and how many pixels a foot takes.
  static (Offset, double) frame(Size size, Brief b, {bool detailed = true}) {
    final margin = detailed ? 30.0 : 4.0;
    final s = math.min((size.width - 2 * margin) / b.width, (size.height - 2 * margin - (detailed ? 22 : 0)) / b.depth);
    return (Offset((size.width - b.width * s) / 2, (size.height - b.depth * s) / 2 - (detailed ? 6 : 0)), s);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final b = plan.brief, floor = plan.floors[level];
    final (origin, s) = frame(size, b, detailed: detailed);
    canvas.translate(origin.dx, origin.dy);

    final fill = Paint();
    final thin = Paint()
      ..style = PaintingStyle.stroke
      ..color = const Color(0xFF7D8D9B)
      ..strokeWidth = 1;
    Rect box(double x, double y, double w, double d) => Rect.fromLTWH(x * s, y * s, w * s, d * s);

    if (b.outline case final o?) {
      final path = Path()..addPolygon([for (final p in o) Offset(p.$1 * s, p.$2 * s)], true);
      if (!b.isFlat) canvas.drawPath(path, fill..color = const Color(0xFFE3EDDB));
      canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..color = const Color(0xFF6F8D63)
            ..strokeWidth = detailed ? 1.8 : 1.2);
      if (detailed) _sides(canvas, o, path, s);
    } else if (!b.isFlat) {
      canvas.drawRect(box(0, 0, b.width, b.depth), fill..color = const Color(0xFFE3EDDB));
      canvas.drawRect(box(0, 0, b.width, b.depth), thin);
    }
    for (final r in floor.rooms) {
      canvas.drawRect(box(r.x, r.y, r.w, r.d), fill..color = _fills[r.type]!);
      if (r.type == RoomType.stair) _stairs(canvas, floor, r, s, thin);
    }
    if (detailed) {
      for (final f in floor.furniture) {
        piece(canvas, f, s, thin);
      }
    }
    for (final w in floor.walls) {
      _wall(canvas, w, floor, s);
    }
    if (!detailed) return;

    for (final r in floor.rooms.where((_) => named)) {
      _label(canvas, r, s);
    }
    _around(canvas, b, s);
  }

  /// The length of each side of an odd plot, just outside its edge.
  void _sides(Canvas canvas, List<Corner> o, Path path, double s) {
    for (var i = 0; i < o.length; i++) {
      final a = Offset(o[i].$1, o[i].$2) * s, q = o[(i + 1) % o.length], b = Offset(q.$1, q.$2) * s, long = (b - a).distance;
      if (long < 40) continue;
      final n = Offset((b - a).dy, -(b - a).dx) / long, mid = (a + b) / 2, out = path.contains(mid + n * 3) ? -n : n;
      // The road's name is written below the front.
      if (out.dy > .9) continue;
      var turn = (b - a).direction;
      if (turn > math.pi / 2 || turn <= -math.pi / 2) turn += math.pi;
      canvas.save();
      final spot = mid + out * 11;
      canvas.translate(spot.dx, spot.dy);
      canvas.rotate(turn);
      _text(canvas, length(sideLength(o, i), unit: unit), Offset.zero, 11, FontWeight.w600);
      canvas.restore();
    }
  }

  /// Building dimensions, road and compass.
  void _around(Canvas canvas, Brief b, double s) {
    // An odd plot has the lengths of its own sides there.
    if (b.outline == null) {
      final wide = Offset((plan.bx + plan.bw / 2) * s, -15);
    _text(canvas, length(plan.bw, unit: unit), wide, 12, FontWeight.w600);
    canvas.save();
    canvas.translate(-15, (plan.by + plan.bd / 2) * s);
    canvas.rotate(-math.pi / 2);
    _text(canvas, length(plan.bd, unit: unit), Offset.zero, 12, FontWeight.w600);
    canvas.restore();
    }
    _text(canvas, b.isFlat ? '${b.facing.label} side' : 'Road (${b.facing.label.toLowerCase()})', Offset(b.width * s / 2, b.depth * s + 16), 12, FontWeight.w600);
    _north(canvas, Offset(b.width * s + 13, -13));
  }

  void _wall(Canvas canvas, Wall w, FloorPlan floor, double s) {
    final p = Paint()..color = ink;
    Offset at(double along, [double off = 0]) =>
        w.vertical ? Offset((w.at + off) * s, (w.from + along) * s) : Offset((w.from + along) * s, (w.at + off) * s);
    if (w.kind == WallKind.rail) {
      canvas.drawLine(at(0), at(w.length), p..strokeWidth = math.max(1, .15 * s));
      return;
    }
    final thick = (w.kind == WallKind.external ? .6 : .4) * s;
    p.strokeWidth = math.max(detailed ? 2 : 1.2, thick);
    p.strokeCap = StrokeCap.square;
    final cut = w.openings.toList()..sort((a, b) => a.from.compareTo(b.from));
    var from = 0.0;
    for (final o in cut) {
      if (o.from - from > .7) canvas.drawLine(at(from), at(o.from - .3), p);
      from = o.to + .3;
    }
    if (w.length - from > -.01) canvas.drawLine(at(math.min(from, w.length)), at(w.length), p);
    if (!detailed) return;

    final fine = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    for (final o in cut) {
      if (o.kind == OpeningKind.window || o.kind == OpeningKind.slider) {
        for (final off in const [-.2, 0.0, .2]) {
          canvas.drawLine(at(o.from, off), at(o.to, off), fine);
        }
      } else if (o.kind != OpeningKind.archway) {
        // The leaf and its swing, opening away from the passage or outside.
        final b = floor.room(w.b);
        final into = o.kind == OpeningKind.entrance ? (w.a == null ? 1 : -1) : b == null || b.type == RoomType.passage ? -1 : 1;
        final hinge = at(o.from), tip = at(o.from, into * o.width), shut = at(o.to);
        canvas.drawLine(hinge, tip, fine);
        final cross = (shut - hinge).dx * (tip - hinge).dy - (shut - hinge).dy * (tip - hinge).dx;
        canvas.drawArc(Rect.fromCircle(center: hinge, radius: o.width * s), (shut - hinge).direction, cross > 0 ? math.pi / 2 : -math.pi / 2, false,
            Paint()
              ..style = PaintingStyle.stroke
              ..color = ink.withValues(alpha: .45));
      }
    }
  }

  void _stairs(Canvas canvas, FloorPlan floor, Room r, double s, Paint p) {
    final side = floor.stairSide(r), sideways = side.isOdd, near = side < 2;
    final run = sideways ? r.w : r.d;
    Offset at(double u, double v) {
      final q = near ? run - u : u;
      return sideways ? Offset((r.x + q) * s, (r.y + v) * s) : Offset((r.x + v) * s, (r.y + q) * s);
    }

    final across = sideways ? r.d : r.w;
    final tread = math.min(.92, (run - 3.4) / 8);
    for (var i = 0; i <= 8; i++) {
      canvas.drawLine(at(.4 + i * tread, 0), at(.4 + i * tread, across), p);
    }
    canvas.drawLine(at(.4, across / 2), at(.4 + 8 * tread, across / 2), p);
  }

  static void piece(Canvas canvas, Furniture f, double s, Paint p) {
    canvas.save();
    canvas.translate(f.x * s, f.y * s);
    canvas.rotate(-f.turn * math.pi / 2);
    final w = f.w * s, d = f.d * s;
    final body = Rect.fromCenter(center: Offset.zero, width: w, height: d);
    final white = Paint()..color = Colors.white.withValues(alpha: .85);
    void shape(Rect r, [double round = 2]) {
      canvas.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(round)), white);
      canvas.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(round)), p);
    }

    switch (f.type) {
      case 'plant':
        canvas.drawCircle(Offset.zero, w / 2, Paint()..color = const Color(0xFFA9CC98));
        canvas.drawCircle(Offset.zero, w / 2, p);
      case 'bed':
        shape(body);
        final n = f.w > 4.5 ? 2 : 1;
        for (var i = 0; i < n; i++) {
          shape(Rect.fromCenter(center: Offset(n == 1 ? 0 : (i - .5) * w / 2, -d / 2 + .9 * s), width: w / n - .5 * s, height: 1.1 * s), 3);
        }
        canvas.drawLine(Offset(-w / 2, -d / 2 + 2.1 * s), Offset(w / 2, -d / 2 + 2.1 * s), p);
      case 'lsofa':
        const deep = 2.9;
        shape(Rect.fromLTWH(-w / 2, -d / 2, w, deep * s), 4);
        shape(Rect.fromLTWH(w / 2 - deep * s, -d / 2, deep * s, d), 4);
        shape(Rect.fromLTRB(-w / 2 + .6 * s, -d / 2 + .7 * s, w / 2 - .7 * s, -d / 2 + deep * s), 2);
        shape(Rect.fromLTRB(w / 2 - deep * s, -d / 2 + .7 * s, w / 2 - .7 * s, d / 2), 2);
      case 'rug':
        canvas.drawRect(body, Paint()..color = const Color(0x55D8C7A8));
        canvas.drawRect(body, p);
        canvas.drawRect(body.deflate(.4 * s), p);
      case 'bunk' || 'cot' || 'charpai':
        shape(body);
        shape(Rect.fromCenter(center: Offset(0, -d / 2 + .9 * s), width: w - .8 * s, height: 1.1 * s), 3);
      case 'roundtable' || 'patio':
        for (var i = 0; i < 4; i++) {
          final a = i * math.pi / 2 + (f.type == 'patio' ? math.pi / 4 : 0);
          canvas.drawCircle(Offset(math.sin(a), math.cos(a)) * w * .38, .65 * s, white);
          canvas.drawCircle(Offset(math.sin(a), math.cos(a)) * w * .38, .65 * s, p);
        }
        canvas.drawCircle(Offset.zero, w * .3, white);
        canvas.drawCircle(Offset.zero, w * .3, p);
      case 'beanbag' || 'pouffe' || 'stool' || 'floorlamp' || 'cylinder' || 'clock':
        canvas.drawCircle(Offset.zero, w / 2, white);
        canvas.drawCircle(Offset.zero, w / 2, p);
      case 'tulsi':
        shape(body, 0);
        canvas.drawCircle(Offset.zero, w * .3, Paint()..color = const Color(0xFFA9CC98));
      case 'bathtub':
        shape(body, 4);
        shape(body.deflate(.35 * s), 8);
      case 'scooter' || 'bicycle':
        shape(Rect.fromCenter(center: Offset.zero, width: w * .3, height: d), 6);
        canvas.drawLine(Offset(-w / 2, d * .28), Offset(w / 2, d * .28), p);
      case 'treadmill':
        shape(body);
        shape(Rect.fromLTRB(-w / 2 + .4 * s, -d / 2 + 1.2 * s, w / 2 - .4 * s, d / 2 - .3 * s));
      case 'sofa' || 'armchair' || 'recliner' || 'diwan' || 'swing' || 'officechair' || 'chair':
        shape(body, 4);
        shape(Rect.fromLTRB(-w / 2 + .6 * s, -d / 2 + .7 * s, w / 2 - .6 * s, d / 2), 2);
      case 'dining':
        final seats = f.w >= 6.5 ? (f.w / 2.2).round() : f.w >= 4.5 ? 2 : 1;
        for (var i = 0; i < seats; i++) {
          final x = -w / 2 + w / seats * (i + .5);
          for (final t in const [-1, 1]) {
            shape(Rect.fromCenter(center: Offset(x, t * (d / 2 + .5 * s)), width: 1.4 * s, height: 1.3 * s));
          }
        }
        shape(body, 3);
      case 'washer':
        shape(body);
        canvas.drawCircle(Offset.zero, w * .32, p);
      case 'sink':
        shape(body);
        shape(body.deflate(.3 * s));
      case 'desk':
        shape(Rect.fromCenter(center: Offset(0, d / 2 + .5 * s), width: 1.4 * s, height: 1.3 * s));
        shape(body);
      case 'counter':
        shape(body, 0);
        shape(Rect.fromCenter(center: Offset(w / 4, 0), width: 1.4 * s, height: 1.1 * s));
        for (final x in const [-.5, .5]) {
          canvas.drawCircle(Offset(-w / 4 + x * s, 0), .32 * s, p);
        }
      case 'wc':
        shape(Rect.fromLTWH(-w / 2, -d / 2, w, .6 * s));
        canvas.drawOval(Rect.fromLTRB(-w / 2 + 1, -d / 2 + .6 * s, w / 2 - 1, d / 2), white);
        canvas.drawOval(Rect.fromLTRB(-w / 2 + 1, -d / 2 + .6 * s, w / 2 - 1, d / 2), p);
      case 'shower':
        shape(body, 0);
        canvas.drawLine(body.topLeft, body.bottomRight, p);
        canvas.drawLine(body.topRight, body.bottomLeft, p);
      case 'basin':
        shape(body);
        canvas.drawOval(body.deflate(.25 * s), p);
      case 'wardrobe':
        shape(body, 0);
        canvas.drawLine(body.topLeft, body.bottomRight, p);
      case 'car':
        shape(body, 1.4 * s);
        shape(Rect.fromCenter(center: Offset(0, -d * .05), width: w * .8, height: d * .45), .8 * s);
      default:
        shape(body);
    }
    canvas.restore();
  }

  void _label(Canvas canvas, Room r, double s) {
    if (r.type == RoomType.stair || r.type == RoomType.passage) {
      if (math.max(r.w, r.d) * s < 60) return;
    }
    // Inside measurements, wall to wall.
    final size = '${length(r.w - .5, unit: unit)} × ${length(r.d - .5, unit: unit)}';
    final upright = r.d > r.w * 1.6 && r.w * s < 70;
    final room = (upright ? r.d : r.w) * s - 8, tall = (upright ? r.w : r.d) * s - 4;
    for (final fs in const [12.0, 11.0, 10.0, 9.0, 8.0]) {
      final painter = TextPainter(
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
        text: TextSpan(style: TextStyle(fontFamily: 'Roboto', color: ink, fontSize: fs, height: 1.2, fontWeight: FontWeight.w700), children: [
          TextSpan(text: r.name),
          if (r.type != RoomType.passage && r.type != RoomType.stair)
            TextSpan(text: '\n$size', style: TextStyle(fontSize: fs - 1, fontWeight: FontWeight.w500)),
        ]),
      )..layout();
      if ((painter.width > room || painter.height > tall) && fs > 8) continue;
      // Still too wide at the smallest size: wrap, and drop it if it cannot fit.
      if (painter.width > room) painter.layout(maxWidth: math.max(room, 1));
      if (painter.height > tall + 4 || painter.width > room + 4) return;
      canvas.save();
      canvas.translate(r.cx * s, r.cy * s);
      if (upright) canvas.rotate(-math.pi / 2);
      final back = Rect.fromCenter(center: Offset.zero, width: painter.width + 6, height: painter.height + 2);
      canvas.drawRRect(RRect.fromRectAndRadius(back, const Radius.circular(4)), Paint()..color = _fills[r.type]!.withValues(alpha: .88));
      painter.paint(canvas, Offset(-painter.width / 2, -painter.height / 2));
      canvas.restore();
      return;
    }
  }

  void _north(Canvas canvas, Offset c) {
    canvas.save();
    canvas.translate(c.dx, c.dy);
    // The top of the drawing points away from the road.
    canvas.rotate(-(plan.brief.facing.degrees + 180) * math.pi / 180);
    canvas.drawPath(Path()..addPolygon(const [Offset(0, -12), Offset(6, 3), Offset(-6, 3)], true), Paint()..color = ink);
    _text(canvas, 'N', const Offset(0, 9), 10, FontWeight.w800);
    canvas.restore();
  }

  void _text(Canvas canvas, String text, Offset centre, double size, FontWeight weight) {
    final p = TextPainter(
      text: TextSpan(text: text, style: TextStyle(fontFamily: 'Roboto', color: ink, fontSize: size, fontWeight: weight)),
      textDirection: TextDirection.ltr,
    )..layout();
    p.paint(canvas, centre - Offset(p.width / 2, p.height / 2));
  }

  @override
  bool shouldRepaint(PlanPainter old) =>
      old.plan != plan || old.level != level || old.unit != unit || old.detailed != detailed;
}

/// One piece of furniture as it looks on the plan, for lists.
class PiecePainter extends CustomPainter {
  const PiecePainter(this.type, this.w, this.d);
  final String type;
  final double w, d;

  @override
  void paint(Canvas canvas, Size size) {
    final hung = Furniture.onWalls.contains(type), deep = hung ? .5 : d;
    canvas.translate(size.width / 2, size.height / 2);
    PlanPainter.piece(
        canvas,
        Furniture(type, 0, 0, w, deep, 0),
        size.shortestSide / math.max(2.4, math.max(w, deep) + (const {'dining', 'desk'}.contains(type) ? 1.6 : 0)),
        Paint()
          ..style = PaintingStyle.stroke
          ..color = ink
          ..strokeWidth = 1.1);
  }

  @override
  bool shouldRepaint(PiecePainter old) => old.type != type || old.w != w || old.d != d;
}
