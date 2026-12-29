import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../core/design.dart';
import '../core/edit.dart';
import '../core/furnish.dart';
import '../core/models.dart';
import '../core/walls.dart';

/// What the owner has selected.
sealed class Pick {
  const Pick();
}

class ItemPick extends Pick {
  const ItemPick(this.item);
  final Furniture item;
}

class RoomPick extends Pick {
  const RoomPick(this.id);
  final String id;
}

/// A wall, or with [open] a boundary between rooms where a wall could stand.
/// [side] is the room it was touched from.
class WallPick extends Pick {
  const WallPick(this.wall, {this.side, this.open = false});
  final Wall wall;
  final String? side;
  final bool open;
}

class OpeningPick extends Pick {
  const OpeningPick(this.wall, this.opening);
  final Wall wall;
  final Opening opening;
}

/// A design being changed, shared by the 2D plan and the 3D view.
class Editor extends ChangeNotifier {
  Editor(this._plan, {int level = 0}) : _level = level.clamp(0, _plan.floors.length - 1);

  HomePlan _plan;
  int _level;
  Pick? _pick;
  final _undo = <HomePlan>[], _redo = <HomePlan>[];

  HomePlan get plan => _plan;
  FloorPlan get floor => _plan.floors[_level];
  int get level => _level;
  Pick? get pick => _pick;
  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;
  bool get changed => _undo.isNotEmpty;

  set level(int v) {
    if (v == _level || v < 0 || v >= _plan.floors.length) return;
    _level = v;
    _pick = null;
    notifyListeners();
  }

  set pick(Pick? p) {
    _pick = p;
    notifyListeners();
  }

  /// Takes in a changed plan. False when there is none, so callers can say why.
  bool apply(HomePlan? next, {Pick? pick}) {
    if (next == null) return false;
    if (!identical(next, _plan)) {
      _undo.add(_plan);
      if (_undo.length > 60) _undo.removeAt(0);
      _redo.clear();
      _plan = next;
    }
    _pick = pick ?? _pick;
    _settle();
    notifyListeners();
    return true;
  }

  /// Shows a change while a finger is still moving. [settle] with the plan the
  /// drag began with turns it into one step to undo.
  void preview(HomePlan next, {Pick? pick}) {
    _plan = next;
    _pick = pick ?? _pick;
    _settle();
    notifyListeners();
  }

  void settle(HomePlan before) {
    if (identical(before, _plan)) return;
    _undo.add(before);
    _redo.clear();
    notifyListeners();
  }

  void undo() => _step(_undo, _redo);
  void redo() => _step(_redo, _undo);
  void _step(List<HomePlan> from, List<HomePlan> to) {
    if (from.isEmpty) return;
    to.add(_plan);
    _plan = from.removeLast();
    _settle();
    notifyListeners();
  }

  /// Finds the selected thing again in the changed plan, or lets go of it.
  void _settle() {
    _level = _level.clamp(0, _plan.floors.length - 1);
    final f = floor;
    _pick = switch (_pick) {
      ItemPick(:final item) => f.furniture.contains(item) ? _pick : null,
      RoomPick(:final id) => f.room(id) == null ? null : _pick,
      WallPick(:final wall, :final side, :final open) => () {
          final now = (open ? openEdges(f) : f.walls).where((w) => sameWall(w, wall)).firstOrNull ?? _twin(open ? openEdges(f) : f.walls, wall);
          return now == null ? null : WallPick(now, side: f.room(side) == null ? null : side, open: open);
        }(),
      OpeningPick(:final wall, :final opening) => () {
          final w = f.walls.where((w) => sameWall(w, wall)).firstOrNull ?? _twin(f.walls, wall);
          final o = w?.openings.where((o) => sameOpening(o, opening)).firstOrNull;
          return o == null ? null : OpeningPick(w!, o);
        }(),
      null => null,
    };
  }

  /// Slides a wall. An outer wall takes the room beside it along.
  bool nudgeWall(Wall w, double by) {
    final g = grips(floor).where((g) => g.vertical == w.vertical && g.at == w.at && g.from <= w.from + .01 && g.to >= w.to - .01).firstOrNull;
    if (g != null) return apply(moveWall(_plan, _level, g, g.at + by));
    final a = floor.room(w.a), b = floor.room(w.b);
    HomePlan? next;
    if (a != null) next = resizeRoom(_plan, _level, a.id, a.x, a.y, a.w + (w.vertical ? by : 0), a.d + (w.vertical ? 0 : by));
    if (next == null && b != null) {
      next = resizeRoom(_plan, _level, b.id, b.x + (w.vertical ? by : 0), b.y + (w.vertical ? 0 : by), b.w - (w.vertical ? by : 0), b.d - (w.vertical ? 0 : by));
    }
    return apply(next);
  }

  /// Slides a door or window along its wall.
  bool nudgeOpening(OpeningPick p, double by) {
    final o = p.opening, next = changeOpening(_plan, _level, p.wall, o, o.at(o.from + by, o.to + by));
    return next != null && _applyOpening(next, p.wall, o.from + by);
  }

  /// Gives a door or window another size or kind. False when it does not fit.
  bool replaceOpening(OpeningPick p, Opening to) {
    final next = changeOpening(_plan, _level, p.wall, p.opening, to);
    return next != null && _applyOpening(next, p.wall, to.from);
  }

  bool _applyOpening(HomePlan next, Wall wall, double near) {
    final w = next.floors[_level].walls.where((w) => sameWall(w, wall)).first;
    final o = w.openings.reduce((a, b) => (b.from - near).abs() < (a.from - near).abs() ? b : a);
    return apply(next, pick: OpeningPick(w, o));
  }

  static Wall? _twin(List<Wall> all, Wall w) => all.where((o) => o.vertical == w.vertical && o.a == w.a && o.b == w.b).firstOrNull;

  // ---- Finding things ----

  static double along(Wall w, double x, double y) => (w.vertical ? y : x) - w.from;
  static double away(Wall w, double x, double y) {
    final s = along(w, x, y), off = ((w.vertical ? x : y) - w.at).abs();
    return off + math.max(0, math.max(-s, s - w.length));
  }

  Furniture? itemAt(double x, double y, double reach) => _nearest(
      floor.furniture.where((f) => f.type != 'art'),
      (f) => math.max(0.0, math.max((x - f.x).abs() - f.spanX / 2, (y - f.y).abs() - f.spanY / 2)),
      reach);

  Pick? structureAt(double x, double y, double reach) {
    (Wall, Opening)? gap;
    var best = reach;
    for (final w in floor.walls) {
      final off = ((w.vertical ? x : y) - w.at).abs(), s = along(w, x, y);
      for (final o in w.openings) {
        final d = off + math.max(0, math.max(o.from - s, s - o.to));
        if (d < best) {
          best = d;
          gap = (w, o);
        }
      }
    }
    if (gap != null) return OpeningPick(gap.$1, gap.$2);
    final wall = _nearest(floor.walls, (w) => away(w, x, y), reach * .8);
    if (wall != null) return WallPick(wall, side: roomAt(floor, x, y)?.id);
    final edge = _nearest(openEdges(floor).where((e) => e.a != null && e.b != null), (w) => away(w, x, y), reach * .5);
    if (edge != null) return WallPick(edge, open: true);
    final room = roomAt(floor, x, y);
    return room == null ? null : RoomPick(room.id);
  }

  static T? _nearest<T>(Iterable<T> all, double Function(T) far, double reach) {
    T? best;
    var least = reach;
    for (final e in all) {
      final d = far(e);
      if (d < least) {
        least = d;
        best = e;
      }
    }
    return best;
  }

  /// What a touch in the 3D view means. [h] is the height, [n] the way the surface faces.
  Pick? touched(int at, int? item, double x, double y, double h, List<double> n, String mat) {
    if (at >= 0 && at < _plan.floors.length) _level = at;
    final f = floor;
    if (item != null) return item < f.furniture.length ? ItemPick(f.furniture[item]) : null;
    final flat = n[1].abs() > .7;
    final side = roomAt(f, x + n[0] * .5, y + n[2] * .5) ?? roomAt(f, x, y);
    if (flat && h < .6) return side == null ? null : RoomPick(side.id);
    final w = _nearest(f.walls, (w) => away(w, x, y), 1.0);
    if (w != null) {
      final s = along(w, x, y);
      for (final o in w.openings) {
        if (s > o.from - .25 && s < o.to + .25 && h > o.sill - .4 && h < o.head + .4) return OpeningPick(w, o);
      }
      return WallPick(w, side: side?.id);
    }
    // An open door leaf stands out from its wall.
    if (mat == 'wood' || mat == 'metal') {
      (Wall, Opening)? door;
      var best = 3.8;
      for (final w in f.walls) {
        for (final o in w.openings.where((o) => o.kind == OpeningKind.door || o.kind == OpeningKind.entrance)) {
          final d = ((w.vertical ? x : y) - w.at).abs() + (along(w, x, y) - o.from).abs();
          if (d < best) {
            best = d;
            door = (w, o);
          }
        }
      }
      if (door != null) return OpeningPick(door.$1, door.$2);
    }
    return side == null ? null : RoomPick(side.id);
  }

  /// The selected thing as a box in feet, for marking it in 3D.
  Map<String, dynamic>? get box => switch (_pick) {
        ItemPick(:final item) => {'item': floor.furniture.indexOf(item), 'level': _level, 'x': item.x, 'y': item.y, 'w': item.spanX, 'd': item.spanY},
        RoomPick(:final id) => switch (floor.room(id)) {
            final r? => {'level': _level, 'x': r.cx, 'y': r.cy, 'w': r.w, 'd': r.d, 'from': 0, 'to': .12},
            _ => null,
          },
        WallPick(:final wall, :final open) => _wallBox(wall, 0, wall.length, 0, open ? .15 : wall.kind == WallKind.rail ? 3.2 : 9.4),
        OpeningPick(:final wall, :final opening) => _wallBox(wall, opening.from, opening.to, opening.sill, opening.head),
        null => null,
      };

  Map<String, dynamic> _wallBox(Wall w, double s, double e, double lo, double hi) {
    final mid = w.from + (s + e) / 2, size = e - s;
    return {'level': _level, 'x': w.vertical ? w.at : mid, 'y': w.vertical ? mid : w.at, 'w': w.vertical ? .7 : size, 'd': w.vertical ? size : .7, 'from': lo, 'to': hi};
  }
}
