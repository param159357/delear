import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../core/plot.dart';
import 'length_field.dart';
import 'theme.dart';

enum PlotKind {
  rectangle('Rectangle'),
  sides('4 different sides'),
  cut('L shape / cut corner'),
  free('Draw any shape');

  const PlotKind(this.label);
  final String label;
}

/// The size and shape of a property, however it is entered.
class PlotController extends ChangeNotifier {
  PlotController() {
    for (final c in _all) {
      c.addListener(_changed);
    }
  }

  final width = LengthController(), depth = LengthController();
  final front = LengthController(), back = LengthController(), left = LengthController(), right = LengthController(), diagonal = LengthController();
  final cutWidth = LengthController(), cutDepth = LengthController();
  late final _all = [width, depth, front, back, left, right, diagonal, cutWidth, cutDepth];

  PlotKind _kind = PlotKind.rectangle;
  PlotKind get kind => _kind;
  set kind(PlotKind k) {
    // Drawing goes on from whatever shape is there already.
    if (k == PlotKind.free) drawn = [...?outline ?? (size == null ? null : _box(size!.$1, size!.$2))];
    if (k == PlotKind.free && drawn.isEmpty) drawn = [(0, 0), (30, 0), (30, 40), (0, 40)];
    _kind = k;
    notifyListeners();
  }

  int _corner = 1;
  int get corner => _corner;
  set corner(int v) {
    _corner = v;
    notifyListeners();
  }

  /// Corners of the drawn shape.
  List<Corner> drawn = [];
  void draw(List<Corner> to) {
    drawn = to;
    notifyListeners();
  }

  void _changed() => notifyListeners();

  static List<Corner> _box(double w, double d) => [(0, 0), (w, 0), (w, d), (0, d)];
  static bool _all0(List<double?> v) => v.every((e) => e != null && e > 0);

  /// The corners, for shapes that are not rectangles.
  List<Corner>? get outline {
    switch (kind) {
      case PlotKind.rectangle:
        return null;
      case PlotKind.sides:
        if (!_all0([front.feet, back.feet, left.feet, right.feet])) return null;
        final g = diagonal.feet;
        return fourSides(front.feet!, right.feet!, back.feet!, left.feet!, g == null || g <= 0 ? null : g);
      case PlotKind.cut:
        if (!_all0([width.feet, depth.feet, cutWidth.feet, cutDepth.feet]) || cutWidth.feet! >= width.feet! - 2 || cutDepth.feet! >= depth.feet! - 2) return null;
        return cutCorner(width.feet!, depth.feet!, corner, cutWidth.feet!, cutDepth.feet!);
      case PlotKind.free:
        final o = tidy(drawn);
        return o.length < 3 ? null : o;
    }
  }

  /// The rectangle around the property.
  (double, double)? get size {
    if (kind == PlotKind.rectangle) return _all0([width.feet, depth.feet]) ? (width.feet!, depth.feet!) : null;
    final o = outline;
    return o == null ? null : (outlineWidth(o), outlineDepth(o));
  }

  /// What is still missing or wrong, else null.
  String? get problem {
    if (size != null) return null;
    return switch (kind) {
      PlotKind.rectangle => 'Enter the width and depth of your property.',
      PlotKind.sides => _all0([front.feet, back.feet, left.feet, right.feet])
          ? 'These four sides cannot meet. Check the lengths, or measure the diagonal and add it.'
          : 'Enter all four sides of your property.',
      PlotKind.cut => _all0([width.feet, depth.feet, cutWidth.feet, cutDepth.feet])
          ? 'The missing corner is too large for this property.'
          : 'Enter the full size and the size of the missing corner.',
      PlotKind.free => 'Draw at least three corners.',
    };
  }

  /// The outline for a brief: null when the shape turns out to be a plain rectangle.
  List<Corner>? get odd {
    final o = outline, s = size;
    return o == null || s == null || (outlineArea(o) - s.$1 * s.$2).abs() < 1 ? null : o;
  }

  @override
  void dispose() {
    for (final c in _all) {
      c.dispose();
    }
    super.dispose();
  }
}

/// Everything to enter the size and shape of a property.
class PlotField extends StatelessWidget {
  const PlotField({super.key, required this.controller, required this.unit, required this.onUnit, this.flat = false, this.enabled = true});
  final PlotController controller;
  final Unit unit;
  final ValueChanged<Unit> onUnit;
  final bool flat, enabled;

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: controller, builder: (context, _) => _build(context));

  Widget _build(BuildContext context) {
    final c = controller, road = flat ? 'balcony side' : 'road';
    const gap = SizedBox(width: 12, height: 12);
    Widget pair(LengthController a, String la, LengthController b, String lb) {
      final one = LengthField(key: ValueKey(la), controller: a, label: la, unit: unit, enabled: enabled), two = LengthField(key: ValueKey(lb), controller: b, label: lb, unit: unit, enabled: enabled);
      // Feet with inches needs two boxes each, so those go below one another.
      return unit == Unit.ftin ? Column(children: [one, gap, two]) : Row(children: [Expanded(child: one), gap, Expanded(child: two)]);
    }

    final o = c.outline, s = c.size, area = o != null ? outlineArea(o) : s == null ? null : s.$1 * s.$2;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 8, runSpacing: 4, children: [
        for (final k in PlotKind.values)
          ChoiceChip(
            avatar: CustomPaint(size: const Size(20, 20), painter: _Icon(k)),
            label: Text(k.label),
            selected: c.kind == k,
            showCheckmark: false,
            onSelected: enabled ? (_) => c.kind = k : null,
          ),
      ]),
      gap,
      if (c.kind == PlotKind.rectangle || c.kind == PlotKind.cut) pair(c.width, flat ? 'Width' : 'Width along road', c.depth, 'Depth'),
      if (c.kind == PlotKind.sides) ...[
        pair(c.front, 'Front (${flat ? 'balcony' : 'road'})', c.back, 'Back'),
        gap,
        pair(c.left, 'Left side', c.right, 'Right side'),
        gap,
        LengthField(controller: c.diagonal, label: 'Diagonal (optional)', unit: unit, enabled: enabled),
        const SizedBox(height: 6),
        const Text('Left and right as seen on the drawing. The diagonal runs from the front left to the back right corner. Without it, the front left corner is taken as square.'),
      ],
      if (c.kind == PlotKind.cut) ...[
        gap,
        const Text('Which corner is missing?', style: TextStyle(fontWeight: FontWeight.w600)),
        Wrap(spacing: 8, runSpacing: 4, children: [
          for (final (i, name) in const ['Back left', 'Back right', 'Front right', 'Front left'].indexed)
            ChoiceChip(label: Text(name), selected: c.corner == i, showCheckmark: false, onSelected: enabled ? (_) => c.corner = i : null),
        ]),
        gap,
        pair(c.cutWidth, 'Missing width', c.cutDepth, 'Missing depth'),
      ],
      const SizedBox(height: 10),
      UnitPicker(unit: unit, onChanged: onUnit),
      if (c.kind == PlotKind.free)
        Padding(padding: const EdgeInsets.only(top: 10), child: _DrawPlot(controller: c, unit: unit, road: road))
      else if (o != null)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: SizedBox(height: 230, width: double.infinity, child: Semantics(label: 'Drawing of the plot', child: CustomPaint(painter: OutlinePainter(o, unit: unit, road: road)))),
        ),
      if (c.kind != PlotKind.rectangle && s == null && _started) Padding(padding: const EdgeInsets.only(top: 8), child: Text(c.problem ?? '')),
      if (area != null && area > 0)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text('Area: ${area.round()} sq ft, ${(area / 9).round()} gaj, ${(area * .092903).round()} m²', style: const TextStyle(fontWeight: FontWeight.w600)),
        ),
    ]);
  }

  bool get _started => controller.kind == PlotKind.sides
      ? PlotController._all0([controller.front.feet, controller.back.feet, controller.left.feet, controller.right.feet])
      : PlotController._all0([controller.width.feet, controller.depth.feet, controller.cutWidth.feet, controller.cutDepth.feet]);
}

class _Icon extends CustomPainter {
  _Icon(this.kind);
  final PlotKind kind;

  @override
  void paint(Canvas canvas, Size size) {
    final pts = switch (kind) {
      PlotKind.rectangle => const [(.15, .1), (.85, .1), (.85, .9), (.15, .9)],
      PlotKind.sides => const [(.3, .15), (.8, .05), (.95, .9), (.05, .9)],
      PlotKind.cut => const [(.1, .1), (.55, .1), (.55, .5), (.9, .5), (.9, .9), (.1, .9)],
      PlotKind.free => const [(.1, .4), (.5, .05), (.95, .35), (.75, .95), (.2, .85)],
    };
    canvas.drawPath(
        Path()..addPolygon([for (final (x, y) in pts) Offset(x * size.width, y * size.height)], true),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8
          ..color = ink);
  }

  @override
  bool shouldRepaint(_Icon old) => old.kind != kind;
}

/// Where an outline lands on a drawing of this size: its origin and scale.
(Offset, double) _fit(Size size, double w, double d) {
  final s = math.min((size.width - 90) / math.max(w, 1), (size.height - 70) / math.max(d, 1));
  return (Offset((size.width - w * s) / 2, (size.height - 20 - d * s) / 2), s);
}

/// A plot with the length of every side. With a [frame], drawing works inside
/// that many feet, so that nothing jumps while a corner is dragged.
class OutlinePainter extends CustomPainter {
  OutlinePainter(this.outline, {required this.unit, required this.road, this.frame, this.chosen, this.handles = false});
  final List<Corner> outline;
  final Unit unit;
  final String road;
  final (double, double)? frame;
  final int? chosen;
  final bool handles;

  @override
  void paint(Canvas canvas, Size size) {
    if (outline.length < 2) return;
    final (w, d) = frame ?? (outlineWidth(outline), outlineDepth(outline));
    final (o, s) = _fit(size, w, d);
    Offset at(Corner p) => o + Offset(p.$1 * s, p.$2 * s);
    if (handles) {
      final grid = Paint()..color = const Color(0x22708090);
      for (var x = 0.0; x <= w + .01; x += 5) {
        canvas.drawLine(at((x, 0)), at((x, d)), grid);
      }
      for (var y = 0.0; y <= d + .01; y += 5) {
        canvas.drawLine(at((0, y)), at((w, y)), grid);
      }
    }
    final bottom = at((0, d)).dy + 6;
    canvas.drawRect(Rect.fromLTRB(at((0, 0)).dx - 10, bottom + 12, at((w, 0)).dx + 10, bottom + 28), Paint()..color = const Color(0xFFDADDE0));
    _text(canvas, road[0].toUpperCase() + road.substring(1), Offset(o.dx + w * s / 2, bottom + 20));
    final path = Path()..addPolygon([for (final p in outline) at(p)], true);
    canvas
      ..drawPath(path, Paint()..color = const Color(0xFFE3EDDB))
      ..drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.2
            ..strokeJoin = StrokeJoin.round
            ..color = ink);
    for (var i = 0; i < outline.length; i++) {
      final a = at(outline[i]), b = at(outline[(i + 1) % outline.length]), mid = (a + b) / 2;
      final long = (b - a).distance;
      if (long < 1) continue;
      final n = Offset((b - a).dy, -(b - a).dx) / long;
      final out = path.contains(mid + n * 4) ? -n : n;
      _text(canvas, length(sideLength(outline, i), unit: unit), mid, out);
      if (handles) {
        canvas.drawCircle(mid, 7, Paint()..color = Colors.white);
        canvas.drawCircle(
            mid,
            7,
            Paint()
              ..style = PaintingStyle.stroke
              ..color = ink);
        canvas.drawLine(mid - const Offset(3.5, 0), mid + const Offset(3.5, 0), Paint()..color = ink);
        canvas.drawLine(mid - const Offset(0, 3.5), mid + const Offset(0, 3.5), Paint()..color = ink);
      }
    }
    if (!handles) return;
    for (final (i, p) in outline.indexed) {
      canvas.drawCircle(at(p), i == chosen ? 11 : 9, Paint()..color = i == chosen ? const Color(0xFFD9822B) : ink);
    }
  }

  /// With [out], the text stands clear of a side that way.
  void _text(Canvas canvas, String text, Offset centre, [Offset out = Offset.zero]) {
    final p = TextPainter(
      text: TextSpan(text: text, style: const TextStyle(color: ink, fontFamily: 'Roboto', fontSize: 12, fontWeight: FontWeight.w600)),
      textDirection: TextDirection.ltr,
    )..layout();
    final clear = out == Offset.zero ? 0.0 : (handles ? 10 : 4) + out.dx.abs() * p.width / 2 + out.dy.abs() * p.height / 2;
    p.paint(canvas, centre + out * clear - Offset(p.width / 2, p.height / 2));
  }

  @override
  bool shouldRepaint(OutlinePainter old) => true;
}

class _DrawPlot extends StatefulWidget {
  const _DrawPlot({required this.controller, required this.unit, required this.road});
  final PlotController controller;
  final Unit unit;
  final String road;

  @override
  State<_DrawPlot> createState() => _DrawPlotState();
}

class _DrawPlotState extends State<_DrawPlot> {
  static const _tall = 330.0;
  int? _chosen;
  bool _dragging = false;
  late (double, double) _frame = _room();
  final _right = LengthController(), _up = LengthController();

  PlotController get _c => widget.controller;

  /// Some room to pull corners outwards.
  (double, double) _room() => ((outlineWidth(_c.drawn) * 1.25 / 5).ceil() * 5.0, (outlineDepth(_c.drawn) * 1.2 / 5).ceil() * 5.0);

  @override
  void dispose() {
    _right.dispose();
    _up.dispose();
    super.dispose();
  }

  void _start(Offset p, Size size) {
    final (o, s) = _fit(size, _frame.$1, _frame.$2);
    Offset at(Corner c) => o + Offset(c.$1 * s, c.$2 * s);
    int? best;
    var gap = 30.0;
    for (final (i, c) in _c.drawn.indexed) {
      final d = (at(c) - p).distance;
      if (d < gap) {
        gap = d;
        best = i;
      }
    }
    if (best == null && _c.drawn.length < 12) {
      // The plus on a side makes a new corner there.
      for (var i = 0; i < _c.drawn.length; i++) {
        final a = _c.drawn[i], b = _c.drawn[(i + 1) % _c.drawn.length], mid = ((a.$1 + b.$1) / 2, (a.$2 + b.$2) / 2);
        if ((at(mid) - p).distance < 24) {
          _c.draw([..._c.drawn]..insert(i + 1, mid));
          best = i + 1;
          break;
        }
      }
    }
    _choose(best);
    _dragging = best != null;
  }

  void _choose(int? i) => setState(() {
        _chosen = i;
        if (i != null) _show();
      });

  void _show() {
    _right.feet = _c.drawn[_chosen!].$1;
    _up.feet = math.max(0, _bottom - _c.drawn[_chosen!].$2);
  }

  double get _bottom => _c.drawn.map((p) => p.$2).reduce(math.max);

  void _move(Offset p, Size size) {
    if (!_dragging || _chosen == null) return;
    final (o, s) = _fit(size, _frame.$1, _frame.$2);
    double snap(double v, Iterable<double> others, double max) {
      final near = others.where((e) => (e - v).abs() < .8).firstOrNull;
      return (near ?? (v * 2).round() / 2).clamp(0, max).toDouble();
    }

    final others = [for (final (i, c) in _c.drawn.indexed) if (i != _chosen) c];
    _put((snap((p.dx - o.dx) / s, others.map((c) => c.$1), _frame.$1), snap((p.dy - o.dy) / s, others.map((c) => c.$2), _frame.$2)));
  }

  void _put(Corner to) {
    final next = [..._c.drawn]..[_chosen!] = to;
    if (tangled(next)) return;
    _c.draw(next);
    _show();
  }

  void _end() => setState(() {
        _dragging = false;
        // Starts at the edge again, with fresh room around it.
        final x = _c.drawn.map((p) => p.$1).reduce(math.min), y = _c.drawn.map((p) => p.$2).reduce(math.min);
        if (x > 0 || y > 0) _c.draw([for (final p in _c.drawn) (p.$1 - x, p.$2 - y)]);
        _frame = _room();
        if (_chosen != null) _show();
      });

  Future<void> _type() async {
    final i = _chosen!;
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Place this corner'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            LengthField(controller: _right, label: 'From the left', unit: widget.unit),
            const SizedBox(height: 12),
            LengthField(controller: _up, label: 'Up from the ${widget.road}', unit: widget.unit),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Place')),
        ],
      ),
    );
    if (!mounted) return;
    final x = _right.feet, up = _up.feet;
    if ((yes ?? false) && x != null && up != null && x <= 200 && up <= 200) {
      // Measured from the lowest of the other corners, which stay where they are.
      final base = [for (final (j, c) in _c.drawn.indexed) if (j != i) c.$2].reduce(math.max);
      _put((x, base - up));
      if (_c.drawn[i] != (x, base - up)) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('The sides would cross each other there.')));
      }
    }
    _end();
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Drag the corners. Tap a plus to add a corner.'),
        const SizedBox(height: 8),
        LayoutBuilder(builder: (_, box) {
          final size = Size(box.maxWidth, _tall);
          return RawGestureDetector(
            gestures: {
              // Wins over the page's own scrolling, which would steal the drag.
              _Grab: GestureRecognizerFactoryWithHandlers<_Grab>(_Grab.new, (g) => g
                ..onStart = ((d) => _start(d.localPosition, size))
                ..onUpdate = ((d) => _move(d.localPosition, size))
                ..onEnd = ((_) => _end())
                ..onCancel = _end),
            },
            child: DecoratedBox(
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0x33708090))),
              child: Semantics(
                label: 'Drawing of the plot, ${_c.drawn.length} corners',
                child: CustomPaint(size: size, painter: OutlinePainter(_c.drawn, unit: widget.unit, road: widget.road, frame: _frame, chosen: _chosen, handles: true)),
              ),
            ),
          );
        }),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 4, children: [
          OutlinedButton.icon(onPressed: _chosen == null ? null : _type, icon: const Icon(Icons.straighten), label: const Text('Exact place')),
          OutlinedButton.icon(
            onPressed: _chosen == null || _c.drawn.length <= 3
                ? null
                : () {
                    final next = [..._c.drawn]..removeAt(_chosen!);
                    if (tangled(next)) return;
                    _c.draw(next);
                    _chosen = null;
                    _end();
                  },
            icon: const Icon(Icons.remove_circle_outline),
            label: const Text('Remove corner'),
          ),
        ]),
      ]);
}

/// A drag that starts at once, in any direction.
class _Grab extends PanGestureRecognizer {
  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    resolve(GestureDisposition.accepted);
  }
}
