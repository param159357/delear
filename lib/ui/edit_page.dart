import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/design.dart';
import '../core/edit.dart';
import '../core/furnish.dart';
import '../core/models.dart';
import '../data/app.dart';
import 'edit_panel.dart';
import 'editor.dart';
import 'plan_page.dart';
import 'plan_painter.dart';
import 'say_it.dart';
import 'theme.dart';

enum EditMode { furniture, walls, rooms }

/// Changes a home on its 2D plan. Pops with the changed plan.
class EditPage extends StatefulWidget {
  const EditPage({super.key, required this.app, required this.plan, required this.level});
  final App app;
  final HomePlan plan;
  final int level;

  @override
  State<EditPage> createState() => _EditPageState();
}

class _EditPageState extends State<EditPage> {
  late final Editor _editor = Editor(widget.plan, level: widget.level)..addListener(_changed);
  late EditMode _mode = widget.plan.floors.first.rooms.isEmpty ? EditMode.rooms : EditMode.furniture;
  final _view = TransformationController();
  Size _size = Size.zero;

  // The drag in progress.
  int _fingers = 0;
  HomePlan? _start;
  void Function(Offset at)? _drag;
  VoidCallback? _tap;
  Offset _down = Offset.zero;
  bool _moved = false;

  /// Where a dragged room would land when it cannot simply move there.
  Room? _ghost;

  FloorPlan get _floor => _editor.floor;

  void _changed() => setState(() {});

  @override
  void dispose() {
    _editor.dispose();
    _view.dispose();
    super.dispose();
  }

  void _tell(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  /// A screen position in feet.
  Offset _feet(Offset p) {
    final (origin, s) = PlanPainter.frame(_size, _editor.plan.brief);
    return (p - origin) / s;
  }

  double get _reach => 24 / PlanPainter.frame(_size, _editor.plan.brief).$2 / _view.value.getMaxScaleOnAxis();

  void _pointerDown(PointerDownEvent e) {
    _fingers++;
    _tap = null;
    if (_fingers > 1) {
      // A second finger means zooming: put everything back.
      if (_drag != null) {
        _drag = null;
        _ghost = null;
        _editor.preview(_start!);
      }
      return;
    }
    final at = _down = _feet(e.localPosition);
    _moved = false;
    _start = _editor.plan;
    _drag = switch (_mode) {
      EditMode.furniture => _grabItem(at),
      EditMode.walls => _grabWall(at),
      EditMode.rooms => _grabRoom(at),
    };
    setState(() {});
  }

  void Function(Offset)? _grabItem(Offset at) {
    final f = _editor.itemAt(at.dx, at.dy, _reach * .6);
    if (f == null) {
      _tap = () {
        final r = roomAt(_floor, at.dx, at.dy);
        _editor.pick = r == null || _editor.pick != null ? null : RoomPick(r.id);
      };
      return null;
    }
    _editor.pick = ItemPick(f);
    final offset = Offset(f.x, f.y) - at;
    var now = f;
    return (p) {
      final to = p + offset, target = snap(_floor, now.moved(to.dx, to.dy));
      final next = placeFurniture(_editor.plan, _editor.level, now, target);
      if (next == null) return;
      now = target;
      _editor.preview(next, pick: ItemPick(target));
    };
  }

  void Function(Offset)? _grabWall(Offset at) {
    final start = _start!, level = _editor.level;
    final hit = _editor.structureAt(at.dx, at.dy, _reach);
    // A yellow handle always means the wall, even over a door.
    final onHandle = grips(_floor).any((g) => ((g.vertical ? Offset(g.at, g.mid) : Offset(g.mid, g.at)) - at).distance < _reach * .6);
    if (hit case OpeningPick(:final wall, :final opening) when !onHandle) {
      _editor.pick = hit;
      return (p) {
        final by = half(wall.vertical ? p.dy - at.dy : p.dx - at.dx);
        final next = by == 0 ? null : changeOpening(start, level, wall, opening, opening.at(opening.from + by, opening.to + by));
        if (next == null) return;
        final w = next.floors[level].walls.firstWhere((w) => sameWall(w, wall));
        final o = w.openings.reduce((a, b) => (b.from - opening.from - by).abs() < (a.from - opening.from - by).abs() ? b : a);
        _editor.preview(next, pick: OpeningPick(w, o));
      };
    }
    WallGrip? grip;
    var best = _reach;
    for (final g in grips(_floor)) {
      final along = (g.vertical ? at.dy : at.dx).clamp(g.from, g.to), off = ((g.vertical ? at.dx : at.dy) - g.at).abs();
      final gap = off + ((g.vertical ? at.dy : at.dx) - along).abs();
      if (gap < best) {
        best = gap;
        grip = g;
      }
    }
    _tap = () => _editor.pick = hit;
    if (grip == null) return null;
    final g = grip;
    return (p) {
      final next = moveWall(start, level, g, (g.at + (g.vertical ? p.dx - at.dx : p.dy - at.dy)).clamp(g.min, g.max));
      if (next != null) _editor.preview(next);
    };
  }

  /// The middle of each side of a room: left, right, back, front.
  static List<Offset> handles(Room r) => [Offset(r.x, r.cy), Offset(r.right, r.cy), Offset(r.cx, r.y), Offset(r.cx, r.front)];

  void Function(Offset)? _grabRoom(Offset at) {
    final start = _start!, level = _editor.level, pick = _editor.pick;
    final r = pick is RoomPick ? _floor.room(pick.id) : null;
    if (r != null) {
      final ends = handles(r);
      var side = -1;
      var best = _reach;
      for (var i = 0; i < 4; i++) {
        final d = (ends[i] - at).distance;
        if (d < best) {
          best = d;
          side = i;
        }
      }
      if (side >= 0) {
        return (p) {
          final across = side < 2, by = across ? p.dx - at.dx : p.dy - at.dy;
          final from = [r.x, r.right, r.y, r.front][side], to = snapEdge(start, level, r.id, across, from + by);
          final next = switch (side) {
            0 => resizeRoom(start, level, r.id, to, r.y, r.right - to, r.d),
            1 => resizeRoom(start, level, r.id, r.x, r.y, to - r.x, r.d),
            2 => resizeRoom(start, level, r.id, r.x, to, r.w, r.front - to),
            _ => resizeRoom(start, level, r.id, r.x, r.y, r.w, to - r.y),
          };
          if (next != null) _editor.preview(next);
        };
      }
      if (r.holds(at.dx, at.dy)) {
        _tap = () => _editor.pick = null;
        return (p) {
          final to = snapRoom(start, level, r.at(r.x + p.dx - at.dx, r.y + p.dy - at.dy));
          final next = moveRoom(start, level, r.id, to.x, to.y);
          _ghost = next == null ? to : null;
          _editor.preview(next ?? start);
        };
      }
    }
    _tap = () {
      final o = roomAt(_floor, at.dx, at.dy);
      _editor.pick = o == null ? null : RoomPick(o.id);
    };
    return null;
  }

  void _pointerMove(PointerMoveEvent e) {
    final at = _feet(e.localPosition);
    if (!_moved && (at - _down).distance < _reach * .25) return;
    _moved = true;
    _drag?.call(at);
  }

  void _pointerUp(PointerEvent e) {
    _fingers = math.max(0, _fingers - 1);
    final tap = _tap, ghost = _ghost, start = _start;
    final dragging = _drag != null;
    setState(() {
      _drag = _tap = null;
      _ghost = null;
    });
    if (e is PointerCancelEvent) {
      if (dragging) _editor.preview(start!);
      return;
    }
    if (!_moved) return tap?.call();
    if (!dragging) return;
    if (ghost != null) {
      // Dropped on another room: the two trade places.
      final other = _floor.rooms.where((r) => r.id != ghost.id && r.holds(ghost.cx, ghost.cy)).firstOrNull;
      final next = other == null ? null : swapRooms(_editor.plan, _editor.level, ghost.id, other.id);
      final name = _floor.room(ghost.id)?.name;
      _editor.apply(next, pick: RoomPick(ghost.id))
          ? _tell('$name and ${other!.name} traded places.')
          : _tell('It does not fit there. Drop it right on another room to trade places.');
      return;
    }
    _editor.settle(start!);
  }

  void _advice(List<String> notes) => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (c) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(c).height * .6),
            child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(20, 0, 20, 20), children: [
              Text('To check', style: Theme.of(c).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              for (final n in notes) Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Text(n, style: const TextStyle(fontSize: 16))),
            ]),
          ),
        ),
      );

  Future<void> _leave() async {
    if (!_editor.changed) return Navigator.pop(context);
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
  Widget build(BuildContext context) {
    final plan = _editor.plan, notes = advice(plan), empty = _floor.rooms.isEmpty;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (did, _) {
        if (!did) _leave();
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Edit'), actions: [
          IconButton(tooltip: 'Type a change', icon: const Icon(Icons.chat_outlined), onPressed: empty ? null : () => sayIt(context, _editor)),
          IconButton(tooltip: 'Undo', icon: const Icon(Icons.undo), onPressed: _editor.canUndo ? _editor.undo : null),
          IconButton(tooltip: 'Redo', icon: const Icon(Icons.redo), onPressed: _editor.canRedo ? _editor.redo : null),
          TextButton(onPressed: plan.floors.first.rooms.isEmpty ? null : () => Navigator.pop(context, plan), child: const Text('Done')),
          const SizedBox(width: 8),
        ]),
        body: Column(children: [
          SegmentedButton<EditMode>(
            segments: const [
              ButtonSegment(value: EditMode.furniture, label: Text('Furniture')),
              ButtonSegment(value: EditMode.walls, label: Text('Walls')),
              ButtonSegment(value: EditMode.rooms, label: Text('Rooms')),
            ],
            selected: {_mode},
            showSelectedIcon: false,
            onSelectionChanged: (v) {
              _mode = v.first;
              _editor.pick = null;
            },
          ),
          if (plan.floors.length > 1)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: FloorPicker(count: plan.floors.length, level: _editor.level, onChanged: (v) => _editor.level = v),
            ),
          if (notes.isNotEmpty && !empty)
            TextButton.icon(
              onPressed: () => _advice(notes),
              icon: const Icon(Icons.info_outline, size: 18),
              label: Text(notes.length == 1 ? notes.first : '${notes.length} things to check'),
            ),
          Expanded(
            child: InteractiveViewer(
              transformationController: _view,
              maxScale: 6,
              panEnabled: _drag == null,
              scaleEnabled: _drag == null,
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
                    painter: PlanPainter(plan, _editor.level, unit: widget.app.store.unit),
                    foregroundPainter: _Marks(plan, _floor, _editor.pick, _mode, _ghost),
                  ),
                );
              }),
            ),
          ),
        ]),
        bottomNavigationBar: EditPanel(
          editor: _editor,
          app: widget.app,
          hint: switch (_mode) {
            EditMode.furniture => 'Drag furniture, or tap a room',
            EditMode.walls => 'Drag a wall, door or window, or tap it',
            EditMode.rooms => 'Tap a room, then drag it or its sides',
          },
        ),
      ),
    );
  }
}

/// The selection, and the handles for what can be dragged.
class _Marks extends CustomPainter {
  _Marks(this.plan, this.floor, this.pick, this.mode, this.ghost);
  final HomePlan plan;
  final FloorPlan floor;
  final Pick? pick;
  final EditMode mode;
  final Room? ghost;

  @override
  void paint(Canvas canvas, Size size) {
    final (origin, s) = PlanPainter.frame(size, plan.brief);
    canvas.translate(origin.dx, origin.dy);
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..color = ink;
    final glow = Paint()..color = sun.withValues(alpha: .35);
    void box(Rect r) {
      final round = RRect.fromRectAndRadius(r, const Radius.circular(5));
      canvas.drawRRect(round, glow);
      canvas.drawRRect(round, edge);
    }

    void handle(Offset c, bool vertical) {
      final r = RRect.fromRectAndRadius(Rect.fromCenter(center: c, width: vertical ? 12 : 26, height: vertical ? 26 : 12), const Radius.circular(6));
      canvas.drawRRect(r, Paint()..color = sun);
      canvas.drawRRect(
          r,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = ink);
    }

    void stretch(Wall w, double from, double to) {
      final a = (w.vertical ? Offset(w.at, w.from + from) : Offset(w.from + from, w.at)) * s;
      final b = (w.vertical ? Offset(w.at, w.from + to) : Offset(w.from + to, w.at)) * s;
      box(Rect.fromPoints(a, b).inflate(7));
    }

    if (mode == EditMode.walls) {
      for (final g in grips(floor)) {
        handle((g.vertical ? Offset(g.at, g.mid) : Offset(g.mid, g.at)) * s, g.vertical);
      }
    }
    switch (pick) {
      case ItemPick(:final item):
        box(Rect.fromCenter(center: Offset(item.x, item.y) * s, width: item.spanX * s + 6, height: item.spanY * s + 6));
      case RoomPick(:final id):
        final r = floor.room(id);
        if (r != null) {
          box(Rect.fromLTWH(r.x * s, r.y * s, r.w * s, r.d * s));
          if (mode == EditMode.rooms) {
            for (final (i, h) in _EditPageState.handles(r).indexed) {
              handle(h * s, i < 2);
            }
          }
        }
      case WallPick(:final wall):
        stretch(wall, 0, wall.length);
      case OpeningPick(:final wall, :final opening):
        stretch(wall, opening.from, opening.to);
      case null:
    }
    if (ghost case final g?) {
      final r = Rect.fromLTWH(g.x * s, g.y * s, g.w * s, g.d * s);
      canvas.drawRect(r, Paint()..color = ink.withValues(alpha: .18));
      canvas.drawRect(r, edge);
    }
  }

  @override
  bool shouldRepaint(_Marks old) => old.plan != plan || old.floor != floor || old.pick != pick || old.mode != mode || old.ghost != ghost;
}
