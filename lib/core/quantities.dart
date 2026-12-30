/// Materials for a home. Bricks, tiles and paint are measured from the plan;
/// cement, steel, sand and aggregate use common rates per sq ft.
library;

import 'dart:math' as math;

import 'models.dart';

class Material {
  const Material(this.name, this.low, this.high, this.unit, this.about);
  final String name, unit, about;
  final double low, high;

  String get amount => (high - low).abs() < 1 ? '${_round(high)} $unit' : '${_round(low)} to ${_round(high)} $unit';

  /// 1,23,456 the Indian way, to a sensible step.
  static String _round(double v) {
    final step = v >= 10000 ? 500 : v >= 1000 ? 50 : v >= 100 ? 10 : 1;
    final s = '${(v / step).round() * step}';
    if (s.length <= 3) return s;
    final head = s.substring(0, s.length - 3).replaceAllMapped(RegExp(r'\B(?=(\d\d)+$)'), (_) => ',');
    return '$head,${s.substring(s.length - 3)}';
  }
}

List<Material> materials(HomePlan p) {
  final built = p.builtArea, flat = p.brief.isFlat;
  var brick = 0.0, floorTile = 0.0, wallTile = 0.0, inside = 0.0, outside = 0.0, glass = 0.0, ceiling = 0.0;
  var doors = 0, windows = 0;
  for (final f in p.floors) {
    for (final w in f.walls) {
      if (w.kind == WallKind.rail) continue;
      final gaps = w.openings.fold(0.0, (s, o) => s + o.width * (o.head - o.sill)), face = math.max(0.0, w.length * 9.5 - gaps);
      final outer = w.kind == WallKind.external;
      brick += face * (outer ? 10 : 5);
      for (final id in [w.a, w.b]) {
        final r = f.room(id);
        if (r == null || r.type.openAir) {
          outside += face;
        } else if (r.type == RoomType.bath) {
          final tiled = math.min(face, math.max(0.0, w.length * 7 - gaps));
          wallTile += tiled;
          inside += face - tiled;
        } else {
          inside += face;
        }
      }
      for (final o in w.openings) {
        switch (o.kind) {
          case OpeningKind.door || OpeningKind.entrance:
            doors++;
          case OpeningKind.window || OpeningKind.slider:
            windows++;
            glass += o.width * (o.head - o.sill);
          case OpeningKind.archway:
        }
      }
    }
    for (final r in f.rooms) {
      if (r.type != RoomType.stair) floorTile += (r.w - .5) * (r.d - .5);
      if (!r.type.openAir) ceiling += (r.w - .5) * (r.d - .5);
    }
    for (final i in f.furniture.where((i) => i.type == 'counter')) {
      wallTile += i.w * 2;
    }
  }
  Material about(String name, double v, String unit, String why) => Material(name, v, v, unit, why);
  return [
    if (!flat) ...[
      Material('Cement', built * .4, built * .5, 'bags of 50 kg', 'Structure, brickwork and plaster'),
      Material('Steel', built * 3.5, built * 4.5, 'kg', 'Your engineer decides the exact amount'),
      Material('Sand', built * 1.2, built * 1.9, 'cu ft', 'Concrete, brickwork and plaster'),
      Material('Aggregate', built * 1.35, built * 2, 'cu ft', 'Stone chips for concrete'),
      about('Bricks', brick * 1.05, 'pieces', '9 inch outer and 4.5 inch inner walls, 5% extra'),
    ],
    about('Floor tiles', floorTile * 1.08, 'sq ft', 'All rooms, 8% extra for cutting'),
    about('Wall tiles', wallTile * 1.08, 'sq ft', 'Bathrooms up to 7 ft and behind the kitchen counter'),
    about('Inside paint', (inside + ceiling) / 60, 'litres', 'Two coats on walls and ceilings'),
    if (!flat) about('Outside paint', outside / 50, 'litres', 'Two coats on the outer walls'),
    about('Doors', doors.toDouble(), 'pieces', 'With frames'),
    about('Windows and glass doors', windows.toDouble(), 'pieces', '${glass.round()} sq ft of glass in all'),
  ];
}
