import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/edit.dart';
import '../core/models.dart';
import 'plan_page.dart';
import 'plan_painter.dart';
import 'theme.dart';

/// Moves furniture and inner walls by hand. Pops with the changed plan.
class EditPage extends StatefulWidget {
  const EditPage({super.key, required this.plan, required this.level, required this.metric});
  final HomePlan plan;
  final int level;
  final bool metric;

  @override
  State<EditPage> createState() => _EditPageState();
}

class _EditPageState extends State<EditPage> {
  late HomePlan _plan = widget.plan;
  late int _level = widget.level;
  final _history = <HomePlan>[];
  final _view = TransformationController();
  bool _walls = false;
  Furniture? _picked;
  Size _size = Size.zero;

  // The drag in progress.
  int _fingers = 0;
  bool _dragging = false, _moved = false;
  HomePlan? _start;
  WallGrip? _grip;
  Offset _offset = Offset.zero, _down = Offset.zero;

  FloorPlan get _floor => _plan.floors[_level];

  @override
  void dispose() {
    _view.dispose();
    super.dispose();
  }

  void _commit(HomePlan next, {Furniture? picked}) => setState(() {
        _history.add(_plan);
        _plan = next;
        _picked = picked;
      });

  void _undo() => setState(() {
        _plan = _history.removeLast();
        _picked = null;
      });

  void _tell(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  /// A screen position in feet.
  Offset _feet(Offset p) {
    final (origin, s) = PlanPainter.frame(_size, _plan.brief);
    return (p - origin) / s;
  }

  double get _reach => 24 / PlanPainter.frame(_size, _plan.brief).$2 / _view.value.getMaxScaleOnAxis();

  Furniture? _itemAt(Offset at) {
    Furniture? best;
    var bestGap = double.infinity;
    for (final f in _floor.furniture) {
      if (f.type == 'art') continue;
      final dx = math.max(0.0, (at.dx - f.x).abs() - f.spanX / 2), dy = math.max(0.0, (at.dy - f.y).abs() - f.spanY / 2);
      final gap = Offset(dx, dy).distance;
      // The item under the finger wins, then the nearest small one.
      if (gap < _reach * .6 && gap < bestGap) {
        bestGap = gap;
        best = f;
      }
    }
    return best;
  }

  WallGrip? _gripAt(Offset at) {
    WallGrip? best;
    var bestGap = _reach;
    for (final g in grips(_floor)) {
      final along = (g.vertical ? at.dy : at.dx).clamp(g.from, g.to), off = ((g.vertical ? at.dx : at.dy) - g.at).abs();
      final gap = off + ((g.vertical ? at.dy : at.dx) - along).abs();
      if (gap < bestGap) {
        bestGap = gap;
        best = g;
      }
    }
    return best;
  }

  void _pointerDown(PointerDownEvent e) {
    _fingers++;
    if (_fingers > 1) {
      // A second finger means zooming: put everything back.
      if (_dragging) {
        setState(() {
          _plan = _start!;
          _dragging = false;
          _picked = null;
        });
      }
      return;
    }
    final at = _down = _feet(e.localPosition);
    _moved = false;
    if (_walls) {
      final g = _gripAt(at);
      setState(() {
        _grip = g;
        _dragging = g != null;
        _start = _plan;
      });
    } else {
      final f = _itemAt(at);
      setState(() {
        _picked = f;
        _dragging = f != null;
        _start = _plan;
        if (f != null) _offset = Offset(f.x, f.y) - at;
      });
    }
  }

  void _pointerMove(PointerMoveEvent e) {
    if (!_dragging) return;
    final at = _feet(e.localPosition);
    if (!_moved && (at - _down).distance < _reach * .25) return;
    _moved = true;
    if (_walls) {
      final g = _grip!;
      final to = (g.at + (g.vertical ? at.dx - _down.dx : at.dy - _down.dy)).clamp(g.min, g.max);
      final next = moveWall(_start!, _level, g, to);
      if (next != null) setState(() => _plan = next);
      return;
    }
    final f = _picked!, to = at + _offset;
    final target = snap(_floor, f.moved(to.dx, to.dy));
    final next = placeFurniture(_plan, _level, f, target);
    if (next != null) {
      setState(() {
        _plan = next;
        _picked = target;
      });
    }
  }

  void _pointerUp(PointerEvent e) {
    _fingers = math.max(0, _fingers - 1);
    if (!_dragging) return;
    setState(() {
      _dragging = false;
      _grip = null;
      if (!identical(_plan, _start)) _history.add(_start!);
    });
  }

  void _turn() {
    final f = _picked!, to = turned(_floor, f);
    final next = to == null ? null : placeFurniture(_plan, _level, f, to);
    next == null ? _tell('There is no room to turn this here.') : _commit(next, picked: to);
  }

  Future<void> _add() async {
    final rooms = [for (final r in _floor.rooms) if (r.type != RoomType.stair && r.type != RoomType.passage) r];
    var room = rooms.first;
    final item = await showModalBottomSheet<(String, String, double, double)>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => SafeArea(
          child: SizedBox(
            height: MediaQuery.sizeOf(c).height * .7,
            child: ListView(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Wrap(spacing: 8, children: [
                  for (final r in rooms) ChoiceChip(label: Text(r.name), selected: r == room, onSelected: (_) => set(() => room = r)),
                ]),
              ),
              for (final i in catalogue)
                ListTile(
                  title: Text(i.$1),
                  subtitle: Text('${length(i.$3, metric: widget.metric)} × ${length(i.$4, metric: widget.metric)}'),
                  trailing: const Icon(Icons.add),
                  onTap: () => Navigator.pop(c, i),
                ),
            ]),
          ),
        ),
      ),
    );
    if (item == null || !mounted) return;
    final done = addFurniture(_plan, _level, room, item.$2, item.$3, item.$4);
    done == null ? _tell('No free space for this in ${room.name}. Move or remove something first.') : _commit(done.$1, picked: done.$2);
  }

  Future<void> _leave() async {
    if (_history.isEmpty) return Navigator.pop(context);
    final drop = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Discard your changes?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Discard')),
          FilledButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep editing')),
        ],
      ),
    );
    if ((drop ?? false) && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (did, _) {
          if (!did) _leave();
        },
        child: Scaffold(
          appBar: AppBar(title: const Text('Edit'), actions: [
            IconButton(tooltip: 'Undo', icon: const Icon(Icons.undo), onPressed: _history.isEmpty ? null : _undo),
            TextButton(onPressed: () => Navigator.pop(context, _plan), child: const Text('Done')),
            const SizedBox(width: 8),
          ]),
          body: Column(children: [
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('Furniture'), icon: Icon(Icons.chair_outlined)),
                ButtonSegment(value: true, label: Text('Walls'), icon: Icon(Icons.straighten)),
              ],
              selected: {_walls},
              showSelectedIcon: false,
              onSelectionChanged: (v) => setState(() {
                _walls = v.first;
                _picked = null;
              }),
            ),
            if (_plan.floors.length > 1)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: FloorPicker(
                  count: _plan.floors.length,
                  level: _level,
                  onChanged: (v) => setState(() {
                    _level = v;
                    _picked = null;
                  }),
                ),
              ),
            Expanded(
              child: InteractiveViewer(
                transformationController: _view,
                maxScale: 6,
                panEnabled: !_dragging,
                scaleEnabled: !_dragging,
                child: LayoutBuilder(builder: (context, box) {
                  _size = box.biggest;
                  return Listener(
                    behavior: HitTestBehavior.opaque,
                    onPointerDown: _pointerDown,
                    onPointerMove: _pointerMove,
                    onPointerUp: _pointerUp,
                    onPointerCancel: _pointerUp,
                    child: CustomPaint(
                      size: _size,
                      painter: PlanPainter(_plan, _level, metric: widget.metric),
                      foregroundPainter: _Marks(_plan, _picked, _walls ? grips(_floor) : const []),
                    ),
                  );
                }),
              ),
            ),
          ]),
          bottomNavigationBar: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: SizedBox(
                height: 52,
                child: _walls
                    ? const Center(child: Text('Drag a yellow handle to move a wall.'))
                    : _picked == null
                        ? OutlinedButton.icon(onPressed: _add, icon: const Icon(Icons.add), label: const Text('Add furniture'))
                        : Row(children: [
                            Expanded(child: OutlinedButton.icon(onPressed: _turn, icon: const Icon(Icons.rotate_right), label: const Text('Turn'))),
                            const SizedBox(width: 12),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () => _commit(removeFurniture(_plan, _level, _picked!)),
                                icon: const Icon(Icons.delete_outline),
                                label: const Text('Remove'),
                              ),
                            ),
                          ]),
              ),
            ),
          ),
        ),
      );
}

/// The picked item and the wall handles.
class _Marks extends CustomPainter {
  _Marks(this.plan, this.picked, this.grips);
  final HomePlan plan;
  final Furniture? picked;
  final List<WallGrip> grips;

  @override
  void paint(Canvas canvas, Size size) {
    final (origin, s) = PlanPainter.frame(size, plan.brief);
    canvas.translate(origin.dx, origin.dy);
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..color = ink;
    final f = picked;
    if (f != null) {
      final r = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(f.x, f.y) * s, width: f.spanX * s + 6, height: f.spanY * s + 6), const Radius.circular(5));
      canvas.drawRRect(r, Paint()..color = sun.withValues(alpha: .35));
      canvas.drawRRect(r, edge);
    }
    for (final g in grips) {
      final c = (g.vertical ? Offset(g.at, g.mid) : Offset(g.mid, g.at)) * s;
      final r = RRect.fromRectAndRadius(Rect.fromCenter(center: c, width: g.vertical ? 12 : 26, height: g.vertical ? 26 : 12), const Radius.circular(6));
      canvas.drawRRect(r, Paint()..color = sun);
      canvas.drawRRect(r, edge..strokeWidth = 1.5);
    }
  }

  @override
  bool shouldRepaint(_Marks old) => old.plan != plan || old.picked != picked || old.grips.length != grips.length;
}
