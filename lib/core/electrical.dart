/// A first plan of electrical points, placed around the furniture.
library;

import 'dart:math' as math;

import 'furnish.dart';
import 'models.dart';

enum PointKind {
  light('Ceiling light', 'L', 12),
  fan('Ceiling fan', 'F', 75),
  board('Switchboard', 'S', 0),
  socket('Socket, 6 A', '6', 60),
  power('Power socket, 16 A', '16', 0),
  ac('AC point, 16 A', 'AC', 1500),
  geyser('Geyser point, 16 A', 'G', 2000),
  tv('TV and internet', 'TV', 120),
  exhaust('Exhaust fan', 'E', 40),
  bell('Door bell', 'B', 0);

  const PointKind(this.label, this.mark, this.watts);
  final String label, mark;
  final int watts;
}

class Point {
  const Point(this.kind, this.room, this.x, this.y, this.use);
  final PointKind kind;
  final Room room;
  final double x, y;
  final String use;
}

List<Point> electricalPoints(FloorPlan f) => [for (final r in f.rooms) ..._room(f, r)];

List<Point> _room(FloorPlan f, Room r) {
  final out = <Point>[];
  // Points that share a spot step aside so each can be read.
  void put(PointKind k, double x, double y, String use) {
    x = x.clamp(r.x + .45, math.max(r.x + .45, r.right - .45)).toDouble();
    y = y.clamp(r.y + .45, math.max(r.y + .45, r.front - .45)).toDouble();
    final alongX = math.min(y - r.y, r.front - y) <= math.min(x - r.x, r.right - x);
    for (var i = 0; i < 12 && out.any((p) => (p.x - x).abs() < 1 && (p.y - y).abs() < 1); i++) {
      alongX ? x += x + 1.1 < r.right - .4 ? 1.1 : -5 : y += y + 1.1 < r.front - .4 ? 1.1 : -5;
      x = x.clamp(r.x + .45, r.right - .45).toDouble();
      y = y.clamp(r.y + .45, r.front - .45).toDouble();
    }
    out.add(Point(k, r, x, y, use));
  }

  /// At the wall behind a piece, [side] feet along it from its middle.
  void behind(Furniture i, double side, PointKind k, String use) {
    final back = i.d / 2;
    final (x, y) = switch (i.turn) { 0 => (i.x + side, i.y - back), 1 => (i.x - back, i.y + side), 2 => (i.x + side, i.y + back), _ => (i.x + back, i.y + side) };
    put(k, x, y, use);
  }

  final items = [for (final i in f.furniture) if (roomAt(f, i.x, i.y)?.id == r.id) i];
  Iterable<Furniture> of(Set<String> types) => items.where((i) => types.contains(i.type));

  // Lights: one, or a pair in larger rooms. Fans over where people sit and sleep.
  final fans = r.type.habitable && r.type != RoomType.kitchen || r.type == RoomType.dining;
  final n = r.area >= 220 ? 4 : r.area >= 90 || fans ? 2 : 1;
  for (var i = 0; i < n; i++) {
    final along = n == 1 ? .5 : n == 2 ? (i == 0 ? .22 : .78) : (i.isEven ? .22 : .78), across = n == 4 ? (i < 2 ? .25 : .75) : .5;
    put(PointKind.light, r.x + r.w * (r.w >= r.d ? along : across), r.y + r.d * (r.w >= r.d ? across : along), 'Light');
  }
  if (fans) put(PointKind.fan, r.cx, r.cy, 'Fan');

  // The switchboard is just inside the door, on the handle side.
  (Wall, Opening)? door;
  for (final w in f.walls) {
    if (w.a != r.id && w.b != r.id) continue;
    for (final o in w.openings.where((o) => o.walkable)) {
      if (door == null || o.kind == OpeningKind.entrance || o.kind == OpeningKind.door && door.$2.kind != OpeningKind.entrance) door = (w, o);
      if (o.kind == OpeningKind.entrance && !r.type.openAir) put(PointKind.bell, w.vertical ? w.at : w.from + o.from - .6, w.vertical ? w.from + o.from - .6 : w.at, 'Bell');
    }
  }
  if (door case (final w, final o)?) {
    final s = w.from + (o.to + .8 < w.length ? o.to + .8 : o.from - .8);
    put(PointKind.board, w.vertical ? w.at : s, w.vertical ? s : w.at, 'Switches');
  } else {
    put(PointKind.board, r.x, r.cy, 'Switches');
  }

  for (final b in of({'bed', 'bunk'})) {
    behind(b, -b.w / 2 - .7, PointKind.socket, 'Bedside charging');
    if (b.w > 4.5) behind(b, b.w / 2 + .7, PointKind.socket, 'Bedside charging');
  }
  for (final t in of({'tv'})) {
    behind(t, 0, PointKind.tv, 'TV, set-top box, Wi-Fi');
    behind(t, t.w / 2, PointKind.socket, 'Speakers');
  }
  for (final s in of({'sofa', 'lsofa', 'recliner'})) {
    behind(s, s.w / 2 + .4, PointKind.socket, 'Lamp or charging');
  }
  for (final d in of({'desk'})) {
    behind(d, 0, PointKind.socket, 'Computer');
    behind(d, 1.2, PointKind.socket, 'Lamp and charging');
  }
  for (final c in of({'counter'})) {
    behind(c, -c.w / 2 + .8, PointKind.power, 'Oven or microwave');
    behind(c, 0, PointKind.power, 'Mixer');
    behind(c, c.w / 2 - .8, PointKind.socket, 'Water purifier');
    behind(c, -c.w / 4, PointKind.socket, 'Chimney');
  }
  for (final (types, kind, use) in const [
    ({'fridge'}, PointKind.power, 'Fridge'), ({'washer'}, PointKind.power, 'Washing machine'), ({'treadmill'}, PointKind.power, 'Treadmill'),
    ({'inverter'}, PointKind.power, 'Inverter'), ({'dresser'}, PointKind.socket, 'Hair dryer'), ({'aquarium', 'mandir', 'floorlamp', 'cooler', 'dining', 'roundtable'}, PointKind.socket, 'Plug point'),
  ]) {
    for (final i in of(types)) {
      behind(i, 0, kind, use);
    }
  }
  if (r.type == RoomType.bedroom || r.type == RoomType.living || r.type == RoomType.lounge) {
    final own = of({'ac'}).firstOrNull;
    if (own != null) {
      behind(own, 0, PointKind.ac, 'Air conditioner');
    } else {
      // High on an outer wall, where the pipe has a short way out.
      (double, double)? best;
      var room = -1.0;
      for (final w in f.walls.where((w) => (w.a == r.id || w.b == r.id) && w.kind == WallKind.external)) {
        // The widest stretch between openings.
        final edges = [0.0, for (final o in [...w.openings]..sort((a, b) => a.from.compareTo(b.from))) ...[o.from, o.to], w.length];
        for (var i = 0; i < edges.length; i += 2) {
          final gap = edges[i + 1] - edges[i], at = w.from + (edges[i] + edges[i + 1]) / 2;
          if (gap > room + .1) (best, room) = (w.vertical ? (w.at, at) : (at, w.at), gap);
        }
      }
      if (best != null) put(PointKind.ac, best.$1, best.$2, 'Air conditioner');
    }
  }
  if (r.type == RoomType.bath) {
    final shower = of({'shower', 'bathtub'}).firstOrNull;
    shower == null ? put(PointKind.geyser, r.right, r.y, 'Geyser') : behind(shower, 0, PointKind.geyser, 'Geyser');
    put(PointKind.exhaust, r.x, r.y, 'Exhaust');
    final basin = of({'basin'}).firstOrNull;
    if (basin != null) behind(basin, basin.w / 2, PointKind.socket, 'Shaver or dryer');
  }
  if (r.type == RoomType.kitchen) put(PointKind.exhaust, r.right, r.y, 'Exhaust');
  if (r.type == RoomType.parking) put(PointKind.power, r.x, r.cy, 'EV or scooter charging');
  if (r.type == RoomType.balcony) put(PointKind.socket, r.x, r.cy, 'Outdoor socket');
  return out;
}

/// Likely load in kilowatts when much is on at once.
double connectedLoad(HomePlan p) {
  var w = 0;
  for (final f in p.floors) {
    for (final e in electricalPoints(f)) {
      w += switch (e.use) {
        'Fridge' => 200, 'Washing machine' => 500, 'Oven or microwave' => 1200, 'Mixer' => 500, 'EV or scooter charging' => 1000, 'Treadmill' => 1200, _ => e.kind.watts,
      };
    }
  }
  return w * .6 / 1000;
}
