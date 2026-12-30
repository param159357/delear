import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../core/models.dart';
import '../data/app.dart';
import '../data/own_items.dart';
import 'engine.dart';
import 'plan_painter.dart';
import 'theme.dart';

/// A furnished floor seen from above at a slant, and where its rooms are in it.
class FloorPicture {
  const FloorPicture(this.bytes, this.labels);
  final Uint8List bytes;
  final List<Map<String, dynamic>> labels;
}

class _Order {
  _Order(this.key, this.plan, this.level, this.style);
  final String key;
  final HomePlan plan;
  final int level;
  final HomeStyle style;
}

/// Makes and keeps pictures of floors. They are drawn by the 3D engine on a
/// [PictureStudio], one at a time, and kept in the phone's cache.
class Pictures extends ChangeNotifier {
  Pictures(this.own);
  final OwnItems own;
  final _ready = <String, FloorPicture>{};
  final _queue = <_Order>[];
  final _asked = <String>{};

  bool get busy => _queue.isNotEmpty;

  static const width = 900;
  static double shapeOf(FloorPlan f) {
    if (f.rooms.isEmpty) return .8;
    double least(double Function(Room) v) => f.rooms.map(v).reduce((a, b) => a < b ? a : b);
    double most(double Function(Room) v) => f.rooms.map(v).reduce((a, b) => a > b ? a : b);
    final w = most((r) => r.right) - least((r) => r.x), d = most((r) => r.front) - least((r) => r.y);
    return ((d * .87 + 4) / (w + 1)).clamp(.55, 1.45);
  }

  static String _keyOf(HomePlan p, int level, HomeStyle style) {
    // The picture changes with the look of the 3D view too, hence the number in front.
    final text = '2${style.name}${p.brief.kind.name}${jsonEncode(p.floors[level].toJson())}';
    var h = 0xcbf29ce484222325;
    for (final c in text.codeUnits) {
      h = (h ^ c) * 0x100000001b3;
    }
    return h.toUnsigned(64).toRadixString(16);
  }

  static Future<File> _file(String key) async => File('${(await getApplicationCacheDirectory()).path}/floors/$key.json');

  /// The picture when it is there. Otherwise it is ordered, and listeners hear about it.
  FloorPicture? of(HomePlan plan, int level, HomeStyle style) {
    if (!Engine.available || plan.floors[level].rooms.isEmpty) return null;
    final key = _keyOf(plan, level, style);
    if (_ready[key] case final p?) return p;
    if (_asked.add(key)) unawaited(_order(_Order(key, plan, level, style)));
    return null;
  }

  /// Waits for a picture, for as long as a slow phone needs. Null when it does not come.
  Future<FloorPicture?> wait(HomePlan plan, int level, HomeStyle style) async {
    if (!Engine.available) return null;
    for (var i = 0; i < 90; i++) {
      if (of(plan, level, style) case final p?) return p;
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    return null;
  }

  Future<void> _order(_Order o) async {
    try {
      final f = await _file(o.key);
      if (await f.exists()) {
        final j = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
        _keep(o.key, FloorPicture(base64Decode(j['data'] as String), (j['labels'] as List).cast<Map<String, dynamic>>()));
        return;
      }
    } catch (e) {
      debugPrint('Picture not in the cache: $e');
    }
    _queue.add(o);
    notifyListeners();
  }

  void _keep(String key, FloorPicture p) {
    if (_ready.length > 24) _ready.remove(_ready.keys.first);
    _ready[key] = p;
    // Asked again if it is dropped from memory later.
    _asked.remove(key);
    notifyListeners();
  }

  Future<void> _done(_Order o, Map<String, dynamic>? m) async {
    _queue.remove(o);
    if (m == null || m['data'] == null) return notifyListeners();
    final data = (m['data'] as String).split(',').last, labels = (m['labels'] as List).cast<Map<String, dynamic>>();
    _keep(o.key, FloorPicture(base64Decode(data), labels));
    try {
      final f = await _file(o.key);
      await f.parent.create(recursive: true);
      await f.writeAsString(jsonEncode({'data': data, 'labels': labels}));
    } catch (e) {
      debugPrint('Picture not cached: $e');
    }
  }
}

/// Runs the 3D engine behind [child] while pictures are waiting to be drawn.
class PictureStudio extends StatelessWidget {
  const PictureStudio({super.key, required this.app, required this.child});
  final App app;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // Only the page in front draws: two engines at once are too much for a phone.
    final front = ModalRoute.isCurrentOf(context) ?? true;
    return Stack(fit: StackFit.expand, children: [
      ListenableBuilder(
        listenable: app.pictures,
        builder: (_, _) => front && app.pictures.busy ? Positioned(left: 0, top: 0, width: 4, height: 4, child: _Easel(app.pictures)) : const SizedBox.shrink(),
      ),
      Positioned.fill(child: ColoredBox(color: Theme.of(context).scaffoldBackgroundColor, child: child)),
    ]);
  }
}

class _Easel extends StatefulWidget {
  const _Easel(this.pictures);
  final Pictures pictures;

  @override
  State<_Easel> createState() => _EaselState();
}

class _EaselState extends State<_Easel> {
  late final Engine _engine = Engine(widget.pictures.own, onMessage: _onMessage, onLoaded: _next);
  _Order? _now;
  Timer? _limit;

  @override
  void dispose() {
    _limit?.cancel();
    super.dispose();
  }

  Future<void> _next() async {
    final queue = widget.pictures._queue;
    if (!mounted || queue.isEmpty) return;
    final o = _now = queue.first;
    // A phone that cannot draw keeps the plain plan.
    _limit = Timer(const Duration(seconds: 45), () => _finish(o, null));
    await _engine.sendPictures(o.plan);
    final h = (Pictures.width * Pictures.shapeOf(o.plan.floors[o.level])).round();
    await _engine.run('snapPlans(${jsonEncode([
          {'id': o.key, 'plan': Engine.json(o.plan, o.style), 'level': o.level, 'w': Pictures.width, 'h': h},
        ])})');
  }

  void _onMessage(Map<String, dynamic> m) {
    final o = _now;
    if (m['type'] == 'snap' && o != null && m['id'] == o.key) _finish(o, m);
    if (m['type'] == 'error' && o != null) _finish(o, null);
  }

  void _finish(_Order o, Map<String, dynamic>? m) {
    _limit?.cancel();
    _now = null;
    unawaited(widget.pictures._done(o, m));
    _next();
  }

  @override
  Widget build(BuildContext context) => WebViewWidget(controller: _engine.web);
}

/// The slanted picture of a floor with room names, or its plan until that is drawn.
class FloorView extends StatelessWidget {
  const FloorView({super.key, required this.app, required this.plan, required this.level, required this.style, this.labels = true});
  final App app;
  final HomePlan plan;
  final int level;
  final HomeStyle style;
  final bool labels;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: app.pictures,
        builder: (context, _) {
          final p = app.pictures.of(plan, level, style), waiting = p == null && Engine.available && app.pictures.busy;
          return AnimatedSwitcher(
            duration: const Duration(milliseconds: 350),
            child: p == null
                ? Stack(key: const ValueKey('plan'), alignment: Alignment.bottomCenter, children: [
                    CustomPaint(size: Size.infinite, painter: PlanPainter(plan, level, detailed: false)),
                    if (waiting && labels)
                      const Padding(padding: EdgeInsets.only(bottom: 4), child: DecoratedBox(
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.all(Radius.circular(8))),
                        child: Padding(padding: EdgeInsets.symmetric(horizontal: 10, vertical: 5), child: Text('Furnishing this layout…')),
                      )),
                  ])
                : Center(
                    key: ValueKey(p),
                    child: AspectRatio(
                      aspectRatio: 1 / Pictures.shapeOf(plan.floors[level]),
                      child: LayoutBuilder(
                        builder: (_, box) => Stack(children: [
                          Positioned.fill(child: Image.memory(p.bytes, fit: BoxFit.fill, gaplessPlayback: true, semanticLabel: '${floorName(level)} floor with furniture')),
                          if (labels) for (final l in p.labels) ?_label(l, box.biggest),
                        ]),
                      ),
                    ),
                  ),
          );
        },
      );

  Widget? _label(Map<String, dynamic> l, Size size) {
    final r = plan.floors[level].room(l['id'] as String?);
    if (r == null || r.type == RoomType.passage || r.type == RoomType.stair) return null;
    double v(String key) => (l[key] as num).toDouble();
    final at = l['at'] as List, w = (v('right') - v('left')) * size.width, h = (v('bottom') - v('top')) * size.height;
    if (w < 34 || h < 16) return null;
    final unit = app.store.unit, roomy = h > 44 && w > 62;
    return Positioned(
      left: (at[0] as num) * size.width - w / 2 + 2,
      top: (at[1] as num) * size.height - 20,
      width: w - 4,
      height: 40,
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: DecoratedBox(
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: .86), borderRadius: BorderRadius.circular(6)),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              child: Text.rich(
                TextSpan(text: w < 62 ? r.name.replaceFirst(' ', '\n') : r.name, style: const TextStyle(fontSize: 11.5, height: 1.2, fontWeight: FontWeight.w700, color: ink), children: [
                  if (roomy) TextSpan(text: '\n${length(r.w - .5, unit: unit)} × ${length(r.d - .5, unit: unit)}', style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w500)),
                ]),
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
