import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../core/models.dart';
import 'plan_painter.dart';
import 'theme.dart';

const disclaimer = 'This plan helps you picture the home. Have an architect or engineer approve it before building.';

/// Bedrooms, living rooms and kitchens that have no window or glass door.
List<String> darkRooms(HomePlan p) => [
      for (final f in p.floors)
        for (final r in f.rooms)
          if (r.type.habitable &&
              !f.walls.any((w) =>
                  (w.a == r.id || w.b == r.id) && w.openings.any((o) => o.kind == OpeningKind.window || o.kind == OpeningKind.slider)))
            p.floors.length > 1 ? '${r.name} (${floorName(f.level).toLowerCase()})' : r.name,
    ];

const _page = Size(595, 842), _sharp = 2.6;

/// An A4 PDF with a page for each floor. Pages are drawn by Flutter, so names
/// in any Indian script come out right.
Future<Uint8List> buildReport(HomePlan plan, String name, {required bool metric}) async {
  final doc = pw.Document(title: name, creator: 'Delear');
  for (var level = 0; level < plan.floors.length; level++) {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(_sharp);
    _drawPage(canvas, plan, level, name, metric);
    final w = (_page.width * _sharp).round(), h = (_page.height * _sharp).round();
    final picture = recorder.endRecording(), image = await picture.toImage(w, h);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    image.dispose();
    picture.dispose();
    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: pw.EdgeInsets.zero,
      build: (_) => pw.Image(pw.RawImage(bytes: bytes!.buffer.asUint8List(), width: w, height: h), fit: pw.BoxFit.fill),
    ));
  }
  return doc.save();
}

void _drawPage(Canvas canvas, HomePlan plan, int level, String name, bool metric) {
  canvas.drawRect(Offset.zero & _page, Paint()..color = Colors.white);
  double text(String t, double x, double y, double size, {FontWeight weight = FontWeight.w400, double width = 515, bool right = false}) {
    final p = TextPainter(
      text: TextSpan(text: t, style: TextStyle(fontFamily: 'Roboto', color: ink, fontSize: size, fontWeight: weight, height: 1.25)),
      textDirection: TextDirection.ltr,
      textAlign: right ? TextAlign.right : TextAlign.left,
      maxLines: 3,
      ellipsis: '…',
    )..layout(minWidth: right ? width : 0, maxWidth: width);
    p.paint(canvas, Offset(x, y));
    return p.height;
  }

  final b = plan.brief, floor = plan.floors[level];
  final title = text(name, 40, 34, 22, weight: FontWeight.w700);
  final about = text('${b.isFlat ? 'Flat' : 'Plot'} ${length(b.width, metric: metric)} × ${length(b.depth, metric: metric)}, ${b.bedrooms} BHK, '
      '${b.facing.label.toLowerCase()} facing, ${areaText(plan.builtArea, metric: metric)} built', 40, 38 + title, 11);
  final below = 38 + title + about;
  if (plan.floors.length > 1) text(level == 0 ? 'Ground floor' : 'Floor $level', 40, below + 4, 14, weight: FontWeight.w700);

  final rooms = [for (final r in floor.rooms) if (r.type != RoomType.passage && r.type != RoomType.stair) r];
  final rows = (rooms.length / 2).ceil(), table = 760.0 - rows * 17, top = below + 26;
  canvas.save();
  canvas.translate(30, top);
  PlanPainter(plan, level, metric: metric).paint(canvas, Size(_page.width - 60, table - top - 14));
  canvas.restore();

  for (final (i, r) in rooms.indexed) {
    final x = i < rows ? 40.0 : 310.0, y = table + (i % rows) * 17;
    text(r.name, x, y, 10, weight: FontWeight.w600, width: 125);
    text('${length(r.w - .5, metric: metric)} × ${length(r.d - .5, metric: metric)}', x + 125, y, 10, width: 120, right: true);
  }
  final dark = darkRooms(plan);
  text('${dark.isEmpty ? '' : 'No window: ${dark.join(', ')}. '}$disclaimer', 40, 778, 9);
}
