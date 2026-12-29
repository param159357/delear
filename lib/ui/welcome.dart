import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/models.dart';
import 'theme.dart';

/// The opening screen. A plan made by this app is drawn, and then stands up.
class WelcomePage extends StatefulWidget {
  const WelcomePage({super.key, required this.onStart, required this.onOwn, required this.onAccount});
  final VoidCallback onStart, onOwn, onAccount;

  @override
  State<WelcomePage> createState() => _WelcomePageState();
}

class _WelcomePageState extends State<WelcomePage> with SingleTickerProviderStateMixin {
  late final _time = AnimationController(vsync: this, duration: const Duration(milliseconds: 3600));
  HouseModel? _model;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final j = jsonDecode(await rootBundle.loadString('assets/sample/home.json')) as Map<String, dynamic>;
    if (!mounted) return;
    setState(() => _model = HouseModel(FloorPlan.fromJson(j)));
    MediaQuery.disableAnimationsOf(context) ? _time.value = 1 : _time.forward();
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final model = _model;
    return AnnotatedRegion(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: const Color(0xFF0F2438),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                const Expanded(child: Text('Delear', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800))),
                IconButton(tooltip: 'Account and plan', color: Colors.white, icon: const Icon(Icons.account_circle_outlined), onPressed: widget.onAccount),
              ]),
              Expanded(
                child: model == null
                    ? const SizedBox()
                    : Semantics(
                        label: 'A furnished two-bedroom home seen from above with its roof off',
                        child: RepaintBoundary(child: CustomPaint(size: Size.infinite, painter: _HousePainter(model, _time))),
                      ),
              ),
              const SizedBox(height: 16),
              const Text('See your home before you build it', style: TextStyle(color: Colors.white, fontSize: 32, height: 1.14, fontWeight: FontWeight.w800, letterSpacing: -.4)),
              const SizedBox(height: 10),
              const Text('Enter your plot or flat size. Compare layouts planned for Indian families, change anything, and walk through it in 3D.',
                  style: TextStyle(color: Color(0xFFB9C8D6), fontSize: 16, height: 1.45)),
              const SizedBox(height: 22),
              FilledButton(
                onPressed: widget.onStart,
                style: FilledButton.styleFrom(backgroundColor: sun, foregroundColor: const Color(0xFF0F2438), textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                child: const Text('Design my home'),
              ),
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: widget.onOwn,
                style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white, side: const BorderSide(color: Color(0xFF486580)), textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                child: const Text('Build it myself'),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

enum _Kind { wall, glass, piece }

class _Block {
  _Block(this.kind, this.x0, this.y0, this.x1, this.y1, this.z0, this.z1);
  final _Kind kind;
  final double x0, y0, x1, y1, z0, z1;

  /// Whether this stands further from the viewer than [o].
  bool behind(_Block o) => x1 <= o.x0 + .32 && y0 < o.y1 || y1 <= o.y0 + .32 && x0 < o.x1;
}

/// A floor as solid blocks, ordered from back to front.
class HouseModel {
  HouseModel(this.floor) {
    const top = 7.5;
    for (final w in floor.walls) {
      final t = w.kind == WallKind.external ? .3 : w.kind == WallKind.rail ? .1 : .2;
      void add(_Kind k, double s, double e, double lo, double hi) {
        if (e - s < .05 || hi - lo < .05) return;
        final a = w.from + s, b = w.from + e;
        _all.add(w.vertical ? _Block(k, w.at - t, a, w.at + t, b, lo, hi) : _Block(k, a, w.at - t, b, w.at + t, lo, hi));
      }

      if (w.kind == WallKind.rail) {
        add(_Kind.wall, 0, w.length, 0, 3);
        continue;
      }
      var at = 0.0;
      for (final o in w.openings) {
        add(_Kind.wall, at, o.from, 0, top);
        if (o.sill > 0) add(_Kind.wall, o.from, o.to, 0, o.sill);
        if (o.kind == OpeningKind.window || o.kind == OpeningKind.slider) add(_Kind.glass, o.from, o.to, o.sill, top);
        at = o.to;
      }
      add(_Kind.wall, at, w.length, 0, top);
    }
    const heights = {'bed': 1.8, 'wardrobe': 6.5, 'fridge': 5.5, 'counter': 3.0, 'dining': 2.5, 'desk': 2.5, 'tv': 1.6, 'coffee': 1.3, 'bookshelf': 5.5, 'cabinet': 3.0, 'mandir': 4.5};
    for (final f in floor.furniture) {
      if (f.type == 'art' || f.type == 'plant') continue;
      _all.add(_Block(_Kind.piece, f.x - f.spanX / 2, f.y - f.spanY / 2, f.x + f.spanX / 2, f.y + f.spanY / 2, 0, heights[f.type] ?? 2.2));
    }
    _sort();
    x0 = floor.rooms.map((r) => r.x).reduce(math.min);
    x1 = floor.rooms.map((r) => r.right).reduce(math.max);
    y0 = floor.rooms.map((r) => r.y).reduce(math.min);
    y1 = floor.rooms.map((r) => r.front).reduce(math.max);
  }

  final FloorPlan floor;
  final _all = <_Block>[];
  late final double x0, x1, y0, y1;

  void _sort() {
    final done = <_Block>{}, open = <_Block>{};
    void visit(_Block b) {
      if (done.contains(b) || !open.add(b)) return;
      for (final o in _all) {
        if (o != b && o.behind(b) && !b.behind(o)) visit(o);
      }
      done.add(b);
    }

    for (final b in _all) {
      visit(b);
    }
    _all
      ..clear()
      ..addAll(done);
  }
}

class _HousePainter extends CustomPainter {
  _HousePainter(this.m, this.time) : super(repaint: time);
  final HouseModel m;
  final Animation<double> time;

  static const _cos = .866, _sin = .5;

  double _part(double from, double to, [Curve curve = Curves.easeInOutCubic]) => curve.transform(((time.value - from) / (to - from)).clamp(0, 1));

  @override
  void paint(Canvas canvas, Size size) {
    final w = m.x1 - m.x0, d = m.y1 - m.y0;
    final s = math.min(size.width / ((w + d) * _cos + 1), size.height / ((w + d) * _sin + 10));
    final left = (size.width - (w + d) * _cos * s) / 2 + d * _cos * s, top = (size.height - ((w + d) * _sin + 8) * s) / 2 + 8 * s;
    Offset at(double x, double y, double z) => Offset(left + ((x - m.x0) - (y - m.y0)) * _cos * s, top + ((x - m.x0) + (y - m.y0)) * _sin * s - z * s);
    Path face(List<Offset> p) => Path()..addPolygon(p, true);

    final drawn = _part(0, .42), up = _part(.36, .82), life = _part(.7, 1, Curves.easeOut);
    final thin = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = const Color(0xFF6F8CA6).withValues(alpha: .9 * drawn);

    // The sheet the plan is drawn on.
    for (final r in m.floor.rooms) {
      final p = face([at(r.x, r.y, 0), at(r.right, r.y, 0), at(r.right, r.front, 0), at(r.x, r.front, 0)]);
      final warm = r.type == RoomType.living || r.type == RoomType.dining || r.type == RoomType.lounge;
      canvas.drawPath(p, Paint()..color = Color.lerp(const Color(0xFF183450), warm ? const Color(0xFFB98B45) : r.type.openAir ? const Color(0xFF3E5A52) : const Color(0xFF54718C), life * .85)!.withValues(alpha: drawn));
    }
    if (up == 0) {
      for (final (i, w) in m.floor.walls.indexed) {
        // Lines appear one after the other, as if drawn by hand.
        final t = (drawn * 1.6 - i / m.floor.walls.length * .6).clamp(0.0, 1.0), e = w.from + w.length * t;
        if (t == 0) continue;
        canvas.drawLine(w.vertical ? at(w.at, w.from, 0) : at(w.from, w.at, 0), w.vertical ? at(w.at, e, 0) : at(e, w.at, 0),
            Paint()
              ..color = Colors.white
              ..strokeWidth = w.kind == WallKind.external ? 2.2 : 1.4);
      }
      return;
    }
    for (final b in m._all) {
      final rise = b.kind == _Kind.piece ? life : up;
      if (rise == 0) continue;
      final lo = b.z0 * rise, hi = b.z1 * rise;
      final (Color lid, Color right, Color front) = switch (b.kind) {
        _Kind.wall => (const Color(0xFFFFFFFF), const Color(0xFFC3D0DB), const Color(0xFF93A9BC)),
        _Kind.glass => (sun.withValues(alpha: .0), sun.withValues(alpha: .16 + .4 * life), sun.withValues(alpha: .12 + .3 * life)),
        _Kind.piece => (const Color(0xFFEAD9BC), const Color(0xFFCDB58D), const Color(0xFFAE946B)),
      };
      canvas.drawPath(face([at(b.x1, b.y0, lo), at(b.x1, b.y1, lo), at(b.x1, b.y1, hi), at(b.x1, b.y0, hi)]), Paint()..color = right);
      canvas.drawPath(face([at(b.x0, b.y1, lo), at(b.x1, b.y1, lo), at(b.x1, b.y1, hi), at(b.x0, b.y1, hi)]), Paint()..color = front);
      final cap = face([at(b.x0, b.y0, hi), at(b.x1, b.y0, hi), at(b.x1, b.y1, hi), at(b.x0, b.y1, hi)]);
      if (b.kind != _Kind.glass) {
        canvas.drawPath(cap, Paint()..color = lid);
      } else {
        canvas.drawPath(cap, thin..color = sun.withValues(alpha: .8 * life));
      }
    }
  }

  @override
  bool shouldRepaint(_HousePainter old) => old.m != m;
}
