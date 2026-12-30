import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../core/checks.dart';
import '../core/cost.dart';
import '../core/electrical.dart';
import '../core/models.dart';
import '../core/plot.dart';
import '../core/quantities.dart';
import '../core/vastu.dart';
import 'overlays.dart';
import 'plan_painter.dart';
import 'review_page.dart' show materialNote, vastuNote, wiringNote;
import 'share_sheet.dart';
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

const _page = Size(595, 842);

/// Adds a page drawn by Flutter. [photos] says what goes where, given the space
/// already used at the top.
Future<void> _addPage(pw.Document doc, String firm, void Function(_Sheet) draw, {double sharp = 2, List<(Uint8List, Rect)> Function(double top)? photos}) async {
  final recorder = ui.PictureRecorder(), sheet = _Sheet(Canvas(recorder)..scale(sharp), firm);
  draw(sheet);
  final w = (_page.width * sharp).round(), h = (_page.height * sharp).round();
  final picture = recorder.endRecording(), image = await picture.toImage(w, h);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  image.dispose();
  picture.dispose();
  final put = photos?.call(sheet.y + 14) ?? const [];
  doc.addPage(pw.Page(
    pageFormat: PdfPageFormat.a4,
    margin: pw.EdgeInsets.zero,
    build: (_) => pw.Stack(children: [
      pw.Positioned.fill(child: pw.Image(pw.RawImage(bytes: bytes!.buffer.asUint8List(), width: w, height: h), fit: pw.BoxFit.fill)),
      for (final (photo, at) in put) pw.Positioned(left: at.left, top: at.top, child: pw.Image(pw.MemoryImage(photo), width: at.width, height: at.height, fit: pw.BoxFit.fill)),
    ]),
  ));
}

/// One picture of the home, a JPEG five units high for every four wide.
/// [room] is null for the front and the view from above.
typedef AlbumPage = ({Uint8List jpeg, Room? room, int level});

/// A brochure for a buyer: the front, the plan of each floor and every room.
Future<Uint8List> buildBrochure(HomePlan plan, String name, List<AlbumPage> album, {required Unit unit, String firm = ''}) async {
  final doc = pw.Document(title: name, creator: 'Delear'), b = plan.brief;
  final whole = album.where((p) => p.room == null).toList(), rooms = album.where((p) => p.room != null).toList();
  if (whole.isNotEmpty) {
    await _addPage(doc, firm, (s) {
      s.heading(name);
      s.line([if (b.outline == null) '${length(b.width, unit: unit)} × ${length(b.depth, unit: unit)}', '${plan.floors.expand((f) => f.rooms).where((r) => r.type == RoomType.bedroom).length} bedrooms', '${b.facing.label} facing'].join(', '));
    }, photos: (top) {
      final high = 770 - top;
      return [(whole.first.jpeg, Rect.fromLTWH((_page.width - high / 1.25) / 2, top, high / 1.25, high))];
    });
  }
  for (var level = 0; level < plan.floors.length; level++) {
    await _addPage(doc, firm, (s) => _drawPlan(s, plan, level, name, unit), sharp: 2.6);
  }
  const wide = 250.0, high = wide * 1.25;
  final pages = [...whole.skip(1), ...rooms];
  for (var i = 0; i < pages.length; i += 4) {
    final some = pages.sublist(i, i + 4 > pages.length ? pages.length : i + 4);
    Offset at(int n) => Offset(40 + (n % 2) * (wide + 15), 84 + (n ~/ 2) * (high + 34));
    await _addPage(doc, firm, (s) {
      s.heading('Inside the home');
      for (final (n, p) in some.indexed) {
        final r = p.room;
        s.text(r == null ? 'The whole home' : '${r.name}, ${length(r.w - .5, unit: unit)} × ${length(r.d - .5, unit: unit)}', at(n).dx, at(n).dy + high + 6, 11);
      }
    }, photos: (_) => [for (final (n, p) in some.indexed) (p.jpeg, at(n) & const Size(wide, high))]);
  }
  return doc.save();
}

/// An A4 PDF with a page for each floor and the parts asked for. Pages are drawn
/// by Flutter, so names in any Indian script come out right. [pictures] holds
/// the furnished picture of each floor, null where there is none.
Future<Uint8List> buildReport(HomePlan plan, String name, {required Unit unit, ReportParts parts = const ReportParts(), List<Uint8List?> pictures = const []}) async {
  final doc = pw.Document(title: name, creator: 'Delear');
  Future<void> page(void Function(_Sheet) draw, {double sharp = 2, Uint8List? photo, double photoShape = 1}) => _addPage(doc, parts.firm, draw, sharp: sharp, photos: (top) {
        if (photo == null) return const [];
        // The picture fills the space under the heading, keeping its shape.
        final room = Size(_page.width - 80, 770 - top), wide = room.width * photoShape <= room.height ? room.width : room.height / photoShape;
        return [(photo, Rect.fromLTWH((_page.width - wide) / 2, top, wide, wide * photoShape))];
      });

  final many = plan.floors.length > 1;
  String floor(int level) => level == 0 ? 'Ground floor' : 'Floor $level';
  for (var level = 0; level < plan.floors.length; level++) {
    await page((s) => _drawPlan(s, plan, level, name, unit), sharp: 2.6);
    final photo = pictures.elementAtOrNull(level);
    if (parts.pictures && photo != null) {
      final jpeg = await compute(_jpeg, photo);
      if (jpeg != null) await page((s) => s.heading(many ? 'Furnished view, ${floor(level).toLowerCase()}' : 'Furnished view'), photo: jpeg.$1, photoShape: jpeg.$2);
    }
  }
  if (parts.vastu) {
    final notes = vastuNotes(plan), checks = homeChecks(plan);
    await page((s) {
      s.heading('Vastu: ${vastuScore(plan)}/100');
      s.line(vastuNote);
      s.y += 6;
      s.drawing(plan, 0, unit, VastuPainter(plan, 0, notes), 330);
      for (final n in notes) {
        final where = many && n.room != null ? ' (${floor(n.level).toLowerCase()})' : '';
        s.row('${n.what}$where', n.zone, switch (n.verdict) { Verdict.good => 'Good', Verdict.fair => 'Okay', Verdict.poor => 'Avoid' }, verdictColour(n.verdict));
      }
    });
    await page((s) {
      s.heading('Home check');
      for (final ok in [false, true]) {
        final some = checks.where((c) => c.ok == ok);
        if (some.isEmpty) continue;
        s.y += 8;
        s.line(ok ? 'Good' : 'To look at', weight: FontWeight.w700, colour: ok ? good : fair);
        for (final c in some) {
          s.line(c.title, weight: FontWeight.w600);
          if (c.detail.isNotEmpty) s.line(c.detail);
          s.y += 4;
        }
      }
    });
  }
  if (parts.wiring) {
    for (var level = 0; level < plan.floors.length; level++) {
      final points = electricalPoints(plan.floors[level]);
      await page((s) {
        s.heading(many ? 'Wiring, ${floor(level).toLowerCase()}' : 'Wiring');
        s.drawing(plan, level, unit, WiringPainter(plan, level), 520, named: false);
        final counts = pointCounts(points).entries.toList(), top = s.y;
        for (final (i, e) in counts.indexed) {
          final x = 40.0 + (i % 2) * 265, y = top + (i ~/ 2) * 18;
          s.canvas.save();
          s.canvas.translate(x, y);
          MarkPainter(e.key).paint(s.canvas, const Size(16, 16));
          s.canvas.restore();
          s.text('${e.key.label}: ${e.value}', x + 22, y + 1, 10.5);
        }
        s.y = top + (counts.length / 2).ceil() * 18 + 8;
        s.line(wiringNote);
      });
    }
  }
  if (parts.costs) {
    await page((s) {
      s.heading('Cost and materials');
      final b = plan.brief;
      for (final f in Finish.values) {
        final e = Estimate.of(plan, f.rate(b));
        s.row('${f.label} finish', f.about, '${rupees(e.low)} to ${rupees(e.high)}', ink);
      }
      s.y += 10;
      for (final m in materials(plan)) {
        s.row(m.name, m.about, m.amount, ink);
      }
      s.y += 10;
      s.line('Rates are typical for India in 2026. Land, approvals${b.isFlat ? '' : ', boundary wall'} and loose furniture are extra.');
      s.line(materialNote);
    });
  }
  return doc.save();
}

(Uint8List, double)? _jpeg(Uint8List bytes) {
  final p = img.decodeImage(bytes);
  if (p == null) return null;
  // Clear parts turn white: JPEG has no transparency.
  final flat = img.compositeImage(img.Image(width: p.width, height: p.height)..clear(img.ColorRgb8(255, 255, 255)), p);
  return (img.encodeJpg(flat, quality: 86), p.height / p.width);
}

/// A page being filled from the top down.
class _Sheet {
  _Sheet(this.canvas, String firm) {
    canvas.drawRect(Offset.zero & _page, Paint()..color = Colors.white);
    if (firm.isNotEmpty) text(firm, 40, 16, 10, weight: FontWeight.w700, right: true);
  }
  final Canvas canvas;
  double y = 34;

  double text(String t, double x, double y, double size, {FontWeight weight = FontWeight.w400, double width = 515, bool right = false, Color colour = ink, int lines = 3}) {
    final p = TextPainter(
      text: TextSpan(text: t, style: TextStyle(fontFamily: 'Roboto', color: colour, fontSize: size, fontWeight: weight, height: 1.25)),
      textDirection: TextDirection.ltr,
      textAlign: right ? TextAlign.right : TextAlign.left,
      maxLines: lines,
      ellipsis: '…',
    )..layout(minWidth: right ? width : 0, maxWidth: width);
    p.paint(canvas, Offset(x, y));
    final h = p.height;
    p.dispose();
    return h;
  }

  void heading(String t) => y += text(t, 40, y, 20, weight: FontWeight.w700) + 6;
  void line(String t, {FontWeight weight = FontWeight.w400, Color colour = ink}) => y += text(t, 40, y, 10.5, weight: weight, colour: colour) + 2;

  void row(String name, String about, String value, Color colour) {
    if (y > 805) return;
    final h = [
      text(name, 40, y, 10.5, weight: FontWeight.w600, width: 150),
      text(about, 195, y, 10, width: 210),
      text(value, 410, y, 10.5, weight: FontWeight.w700, width: 145, right: true, colour: colour),
    ].reduce((a, b) => a > b ? a : b);
    y += h + 4;
  }

  void drawing(HomePlan plan, int level, Unit unit, CustomPainter over, double height, {bool named = true}) {
    final size = Size(_page.width - 60, height);
    for (final p in [PlanPainter(plan, level, named: named, unit: unit), over]) {
      canvas.save();
      canvas.translate(30, y);
      p.paint(canvas, size);
      canvas.restore();
    }
    y += height + 10;
  }
}

void _drawPlan(_Sheet s, HomePlan plan, int level, String name, Unit unit) {
  final b = plan.brief, floor = plan.floors[level];
  final title = s.text(name, 40, 34, 22, weight: FontWeight.w700);
  final about = s.text('${b.isFlat ? 'Flat' : 'Plot'} ${length(b.width, unit: unit)} × ${length(b.depth, unit: unit)}${b.outline == null ? '' : ' (odd shape, ${areaText(plotArea(b), unit: unit)})'}, ${b.bedrooms == 0 ? 'own design' : '${b.bedrooms} BHK'}, '
      '${b.facing.label.toLowerCase()} facing, ${areaText(plan.builtArea, unit: unit)} built', 40, 38 + title, 11);
  final below = 38 + title + about;
  if (plan.floors.length > 1) s.text(level == 0 ? 'Ground floor' : 'Floor $level', 40, below + 4, 14, weight: FontWeight.w700);

  final rooms = [for (final r in floor.rooms) if (r.type != RoomType.passage && r.type != RoomType.stair) r];
  final rows = (rooms.length / 2).ceil(), table = 760.0 - rows * 17, top = below + 26;
  s.canvas.save();
  s.canvas.translate(30, top);
  PlanPainter(plan, level, unit: unit).paint(s.canvas, Size(_page.width - 60, table - top - 14));
  s.canvas.restore();

  for (final (i, r) in rooms.indexed) {
    final x = i < rows ? 40.0 : 310.0, y = table + (i % rows) * 17;
    s.text(r.name, x, y, 10, weight: FontWeight.w600, width: 125);
    s.text('${length(r.w - .5, unit: unit)} × ${length(r.d - .5, unit: unit)}', x + 125, y, 10, width: 120, right: true);
  }
  final dark = darkRooms(plan);
  s.text('${dark.isEmpty ? '' : 'No window: ${dark.join(', ')}. '}$disclaimer', 40, 778, 9);
}
