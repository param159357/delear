import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/electrical.dart';
import '../core/models.dart';
import '../core/vastu.dart';
import 'plan_painter.dart';
import 'theme.dart';

const good = Color(0xFF2E7D5B), fair = Color(0xFFC98A1B), poor = Color(0xFFC0392B);

Color verdictColour(Verdict v) => switch (v) { Verdict.good => good, Verdict.fair => fair, Verdict.poor => poor };

void _write(Canvas canvas, String text, Offset at, double size, Color colour, {Color? behind}) {
  final p = TextPainter(
    text: TextSpan(text: text, style: TextStyle(fontFamily: 'Roboto', fontSize: size, color: colour, fontWeight: FontWeight.w800, height: 1)),
    textDirection: TextDirection.ltr,
  )..layout();
  final box = Rect.fromCenter(center: at, width: p.width, height: p.height);
  if (behind != null) canvas.drawRRect(RRect.fromRectAndRadius(box.inflate(3), const Radius.circular(4)), Paint()..color = behind);
  p.paint(canvas, box.topLeft);
}

/// The eight directions over a plan, with each room in the colour of its verdict.
class VastuPainter extends CustomPainter {
  const VastuPainter(this.plan, this.level, this.notes);
  final HomePlan plan;
  final int level;
  final List<VastuNote> notes;

  @override
  void paint(Canvas canvas, Size size) {
    final (origin, s) = PlanPainter.frame(size, plan.brief);
    canvas.save();
    canvas.translate(origin.dx, origin.dy);
    for (final n in notes) {
      final r = n.level == level ? plan.floors[level].room(n.room) : null;
      if (r != null) canvas.drawRect(Rect.fromLTWH(r.x * s, r.y * s, r.w * s, r.d * s).deflate(1), Paint()..color = verdictColour(n.verdict).withValues(alpha: .3));
    }
    final box = Rect.fromLTWH(plan.bx * s, plan.by * s, plan.bw * s, plan.bd * s), c = box.center;
    final thin = Paint()
      ..color = const Color(0x99B3541E)
      ..strokeWidth = 1.2;
    // The same wedges that zoneAt uses, which stretch with the home.
    Offset edge(double bearing, double reach) {
      final a = (bearing - plan.brief.facing.degrees - 180) * math.pi / 180, x = math.sin(a), y = -math.cos(a), k = reach / math.max(x.abs(), y.abs());
      return c + Offset(x * k * box.width / 2, y * k * box.height / 2);
    }

    for (var i = 0; i < 8; i++) {
      canvas.drawLine(edge(i * 45 + 22.5, .12), edge(i * 45 + 22.5, 1), thin);
      _write(canvas, const ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'][i], edge(i * 45, .93), 11, Colors.white, behind: const Color(0xE6B3541E));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(VastuPainter old) => old.plan != plan || old.level != level;
}

const _colours = {
  PointKind.light: Color(0xFFE09B00), PointKind.fan: Color(0xFF2B7BBA), PointKind.board: ink, PointKind.socket: Color(0xFF2E7D5B), PointKind.power: Color(0xFFC0392B),
  PointKind.ac: Color(0xFF0E8A9A), PointKind.geyser: Color(0xFFB0451F), PointKind.tv: Color(0xFF7247A5), PointKind.exhaust: Color(0xFF6A7681), PointKind.bell: Color(0xFFA0522D),
};

void _point(Canvas canvas, PointKind k, Offset at, double r) {
  canvas.drawCircle(at, r + 1.2, Paint()..color = Colors.white);
  canvas.drawCircle(at, r, Paint()..color = _colours[k]!);
  _write(canvas, k.mark, at, r * (k.mark.length > 1 ? .95 : 1.25), Colors.white);
}

/// Electrical points over a plan.
class WiringPainter extends CustomPainter {
  WiringPainter(this.plan, this.level) : points = electricalPoints(plan.floors[level]);
  final HomePlan plan;
  final int level;
  final List<Point> points;

  @override
  void paint(Canvas canvas, Size size) {
    final (origin, s) = PlanPainter.frame(size, plan.brief);
    final r = (s * .48).clamp(4.5, 9.0);
    // Names go below the middle, where the fans and lights are.
    for (final room in plan.floors[level].rooms) {
      if (room.type == RoomType.passage || room.type == RoomType.stair) continue;
      _write(canvas, room.name, origin + Offset(room.cx * s, (room.cy + (room.d > 7 ? 2.2 : 1.3)) * s), (s * .75).clamp(7, 11), ink, behind: const Color(0xCCFFFFFF));
    }
    for (final p in points) {
      _point(canvas, p.kind, origin + Offset(p.x * s, p.y * s), r);
    }
  }

  @override
  bool shouldRepaint(WiringPainter old) => old.plan != plan || old.level != level;
}

/// One mark of the electrical plan, for its key.
class MarkPainter extends CustomPainter {
  const MarkPainter(this.kind);
  final PointKind kind;

  @override
  void paint(Canvas canvas, Size size) => _point(canvas, kind, size.center(Offset.zero), size.shortestSide / 2 - 2);

  @override
  bool shouldRepaint(MarkPainter old) => old.kind != kind;
}

/// How many of each point there are.
Map<PointKind, int> pointCounts(Iterable<Point> points) => {
      for (final k in PointKind.values)
        if (points.any((p) => p.kind == k)) k: points.where((p) => p.kind == k).length,
    };
