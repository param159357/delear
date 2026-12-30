/// Homes laid out the way Indian families tend to want them.
///
/// Guests see the sit-out and living room; dining sits in the middle, with the
/// kitchen and its utility opening off it; bedrooms lie behind a small lobby,
/// out of sight. Upstairs a family lounge takes the middle. A floor is three
/// bands from the road to the back, and the best filling is found for each
/// band before they are joined.
library;

import 'dart:math' as math;

import 'generator.dart' show fitness, roominess;
import 'models.dart';
import 'plot.dart';

/// Whether two rooms share at least [least] feet of wall.
bool touch(Room a, Room b, [double least = 3]) {
  final x = math.min(a.right, b.right) - math.max(a.x, b.x), y = math.min(a.front, b.front) - math.max(a.y, b.y);
  return (x.abs() < .01 && y >= least) || (y.abs() < .01 && x >= least);
}

/// A room before it has an id: [t] is feet back from the road side.
class _Cell {
  const _Cell(this.type, this.x, this.t, this.w, this.d, {this.tag = '', this.owner});
  final RoomType type;
  final double x, t, w, d;
  final String tag;
  final String? owner;
}

/// One way to fill a band, with what it adds to the floor.
class _Zone {
  _Zone(this.key, this.cells, {this.bonus = 0}) {
    for (final c in cells) {
      if (c.type == RoomType.bedroom) beds++;
      if (c.type == RoomType.bath) baths++;
      if (c.type == RoomType.pooja) pooja = true;
      if (c.type == RoomType.passage || c.type == RoomType.stair) continue;
      final k = c.type.habitable || c.type == RoomType.dining ? 2.0 : 1.0;
      final f = fitness(Room('', c.type, 0, 0, c.w, c.d), _roomy);
      sum += f * k;
      weight += k;
      worst = math.min(worst, f);
    }
  }
  final String key;
  final List<_Cell> cells;
  final double bonus;
  int beds = 0, baths = 0;
  bool pooja = false;
  double sum = 0, weight = 0, worst = 1;
}

/// How generous rooms should be on the plot being planned.
double _roomy = 1;

class _Floor {
  _Floor(this.zones, this.quality);
  final List<_Zone> zones;
  final double quality;
}

double _half(double v) => (v * 2).roundToDouble() / 2;

/// Candidate homes for a building of this size, each with a name for its kind.
Iterable<(List<List<Room>>, String)> familyHomes(Brief b, double w, double d, {required bool porch}) sync* {
  if (d < 20 || w > 64) return;
  _roomy = roominess(b);
  if (w < 21) {
    if (w >= 14) yield* _narrow(b, w, d, porch: porch);
    return;
  }
  final storeys = b.floors > 1;
  final rights = storeys ? const [9.5, 10.0, 11.0, 12.0] : const [0.0, 5.0, 6.0, 7.5, 10.0, 11.0, 12.0];
  final wide = w > 40 ? w / 40 : 1.0;
  final best = <String, (double, List<_Floor>)>{};
  for (final back in const [0.0, 10.0, 11.0, 12.0, 13.0, 14.0, 15.0]) {
    for (final middle in const [8.0, 9.0, 10.0, 11.0, 12.0, 13.0]) {
      final front = _half(d - back - middle);
      if (front < 10 || front > 21) continue;
      for (final l0 in const [7.5, 8.5, 9.5, 11.0]) {
        final left = _half(l0 * wide);
        for (final r0 in rights) {
          final right = storeys && r0 < 10 ? r0 : _half(r0 * math.min(wide, 1.3)), mid = w - left - right;
          if (mid < 8 || mid > 20) continue;
          final s = _Shell(b, w, front, middle, back, left, right);
          final grounds = _join(s, _trim(s.groundFronts(porch)), _trim(s.groundLefts()), _trim(s.groundRights()), _trim(s.backs('g')), ground: true);
          if (grounds.isEmpty) continue;
          if (!storeys) {
            for (final e in grounds.entries) {
              if (e.key != (b.bedrooms, b.bathrooms, b.pooja)) continue;
              _keep(best, [e.value]);
            }
            continue;
          }
          final uppers = _join(s, _trim(s.upperFronts()), _trim(s.upperLefts()), _trim(s.upperRights()), _trim(s.backs('u')), ground: false);
          for (final g in grounds.entries) {
            final (gBeds, gBaths, pooja) = g.key;
            if (pooja != b.pooja || gBaths < 1) continue;
            final beds = b.bedrooms - gBeds, baths = b.bathrooms - gBaths;
            if (b.floors == 2) {
              final u = uppers[(beds, baths, false)];
              if (u != null) _keep(best, [g.value, u]);
            } else {
              for (final u in uppers.entries) {
                final other = uppers[(beds - u.key.$1, baths - u.key.$2, false)];
                if (other != null && u.key.$2 > 0 && baths - u.key.$2 > 0 && u.key.$1 >= beds - u.key.$1) _keep(best, [g.value, u.value, other]);
              }
            }
          }
        }
      }
    }
  }
  for (final e in best.entries) {
    yield ([for (final (level, f) in e.value.$2.indexed) _rooms(f, level, d)], e.key);
  }
}

void _keep(Map<String, (double, List<_Floor>)> best, List<_Floor> floors) {
  final q = floors.fold(0.0, (s, f) => s + f.quality) / floors.length;
  final key = 'family/${[for (final f in floors) [for (final z in f.zones) z.key].join('+')].join('|')}';
  final old = best[key];
  if (old == null || q > old.$1) best[key] = (q, floors);
}

/// Keeps the few best shapes of each kind of filling, to spare the phone.
List<_Zone> _trim(List<_Zone> all) {
  final kinds = <String, List<_Zone>>{};
  for (final z in all) {
    (kinds[z.key] ??= []).add(z);
  }
  double worth(_Zone z) => z.weight == 0 ? 0 : z.sum / z.weight;
  return [
    for (final l in kinds.values) ...(l..sort((a, b) => worth(b).compareTo(worth(a)))).take(2),
  ];
}

/// The best floor for each count of bedrooms and baths.
Map<(int, int, bool), _Floor> _join(_Shell s, List<_Zone> fronts, List<_Zone> lefts, List<_Zone> rights, List<_Zone> backs, {required bool ground}) {
  final out = <(int, int, bool), _Floor>{};
  for (final f in fronts) {
    for (final r in rights) {
      if (f.pooja && r.pooja) continue;
      for (final l in lefts) {
        for (final k in backs) {
          if (k.pooja && r.pooja) continue;
          final zones = [f, l, r, k];
          final sum = f.sum + l.sum + r.sum + k.sum + s.centre.$1, weight = f.weight + l.weight + r.weight + k.weight + s.centre.$2;
          // Guests need a toilet that is not someone's own.
          final shared = ground && zones.any((z) => z.cells.any((c) => c.type == RoomType.bath && c.owner == null));
          final q = sum / weight + (shared ? .06 : 0) + f.bonus + l.bonus + r.bonus + k.bonus;
          final key = (f.beds + l.beds + r.beds + k.beds, f.baths + l.baths + r.baths + k.baths, r.pooja || k.pooja || f.pooja);
          final old = out[key];
          if (old != null && old.quality >= q) continue;
          final floor = [...zones, s.centreZone(ground)];
          if (!_sound(floor)) continue;
          out[key] = _Floor(floor, q);
        }
      }
    }
  }
  return out;
}

/// Rooms that depend on a neighbour in another band must really touch it.
bool _sound(List<_Zone> zones) {
  final cells = [for (final z in zones) ...z.cells];
  bool near(_Cell a, _Cell b, [double least = 3]) =>
      touch(Room('', a.type, a.x, a.t, a.w, a.d), Room('', b.type, b.x, b.t, b.w, b.d), least);
  const hubs = {RoomType.passage, RoomType.lounge, RoomType.dining, RoomType.living};
  // Everything people walk through hangs together.
  final flow = cells.where((c) => hubs.contains(c.type)).toList(), joined = {flow.first}, queue = [flow.first];
  while (queue.isNotEmpty) {
    final at = queue.removeLast();
    for (final o in flow) {
      if (!joined.contains(o) && near(at, o) && joined.add(o)) queue.add(o);
    }
  }
  for (final c in cells) {
    if (c.type.openAir) continue;
    if (c.owner != null) {
      if (!cells.any((o) => o.tag == c.owner && near(o, c))) return false;
    } else if (c.type == RoomType.utility) {
      if (!cells.any((o) => o.type == RoomType.kitchen && near(o, c))) return false;
    } else if (hubs.contains(c.type)) {
      if (!joined.contains(c)) return false;
    } else {
      if (!cells.any((o) => hubs.contains(o.type) && near(o, c))) return false;
    }
  }
  return true;
}

List<Room> _rooms(_Floor f, int level, double depth, {int side = 3}) {
  final id = 'f$level';
  var n = 0;
  String name(String tag) => '$id-$tag';
  return [
    for (final z in f.zones)
      for (final c in z.cells)
        Room(c.tag.isEmpty ? '$id-${n++}' : name(c.tag), c.type, c.x, depth - c.t - c.d, c.w, c.d,
            owner: c.owner == null ? null : name(c.owner!), side: c.type == RoomType.stair ? side : null),
  ];
}

/// The bands and columns one home is cut into, the same on every floor so
/// that walls and stairs stand above one another.
class _Shell {
  _Shell(this.b, this.w, this.front, this.middle, this.back, this.left, this.right) {
    final z = centreZone(true);
    centre = (z.sum, z.weight);
  }
  final Brief b;
  final double w, front, middle, back, left, right;
  late final (double, double) centre;

  double get mid => w - left - right;
  bool get storeys => b.floors > 1;

  late final _dining = _Zone('', [_Cell(RoomType.dining, left, front, mid, middle)]);
  late final _lounge = _Zone('', [_Cell(RoomType.lounge, left, front, mid, middle)]);
  _Zone centreZone(bool ground) => ground ? _dining : _lounge;

  // ---- Ground floor ----

  List<_Zone> groundFronts(bool porch) {
    final out = <_Zone>[];
    // The living room, with a sit-out or balcony before it when there is depth.
    void living(String key, List<_Cell> beside, double x, double width) {
      if (width < 10 || width > 26) return;
      out.add(_Zone('$key.', [...beside, _Cell(RoomType.living, x, 0, width, front)]));
      for (final deep in const [4.0, 5.0, 6.0]) {
        if (front - deep < 10) continue;
        out.add(_Zone('${key}s', [
          ...beside,
          _Cell(b.isFlat ? RoomType.balcony : RoomType.sitout, x, 0, width, deep),
          _Cell(RoomType.living, x, deep, width, front - deep),
        ], bonus: .03));
      }
    }

    if (porch) {
      if (front < 14.5) return out;
      for (final p in const [9.5, 10.5, 12.0]) {
        // A car takes about 16 feet; what is left behind it becomes a store.
        final spare = front - 16, deep = spare >= 4 ? 16.0 : front;
        for (final onRight in const [false, true]) {
          final x = onRight ? w - p : 0.0;
          final car = [_Cell(RoomType.parking, x, 0, p, deep), if (deep < front) _Cell(RoomType.store, x, deep, p, front - deep)];
          living(onRight ? 'Pr' : 'Pl', car, onRight ? 0 : p, w - p);
          if (w - p >= 21) {
            for (final g in const [10.0, 11.5, 13.0]) {
              living(onRight ? 'PrG' : 'PlG', [...car, _Cell(RoomType.bedroom, onRight ? 0 : w - g, 0, g, front, tag: 'guest')], onRight ? g : p, w - p - g);
            }
          }
        }
      }
      return out;
    }
    living('L', const [], 0, w);
    for (final g in const [10.0, 11.0, 12.0, 13.5]) {
      living('Gr', [_Cell(RoomType.bedroom, w - g, 0, g, front, tag: 'guest')], 0, w - g);
      living('Gl', [_Cell(RoomType.bedroom, 0, 0, g, front, tag: 'guest')], g, w - g);
    }
    if (w > 38) {
      living('Gw', [_Cell(RoomType.bedroom, w - 16, 0, 16, front, tag: 'guest')], 0, w - 16);
    }
    // A flat is entered from its side, so its living room must reach one.
    if (w >= 32 && !b.isFlat) {
      for (final g in const [11.0, 12.0, 13.5]) {
        for (final o in const [8.5, 10.0]) {
          final bed = _Cell(RoomType.bedroom, w - g, 0, g, front, tag: 'guest');
          living('GrS', [bed, _Cell(RoomType.study, 0, 0, o, front)], o, w - g - o);
          living('GrG', [bed, _Cell(RoomType.bedroom, 0, 0, o + 1.5, front, tag: 'left')], o + 1.5, w - g - o - 1.5);
        }
      }
    }
    for (final g in const [8.0, 9.0, 10.0]) {
      living('Sr', [_Cell(RoomType.study, w - g, 0, g, front)], 0, w - g);
    }
    return out;
  }

  List<_Zone> groundLefts() => [
        _Zone('K', [_Cell(RoomType.kitchen, 0, front, left, middle)]),
        for (final u in const [4.0, 4.5, 5.0])
          if (middle - u >= 6.5 && (middle - u) * left >= 52)
            _Zone('Ku', [_Cell(RoomType.kitchen, 0, front, left, middle - u), _Cell(RoomType.utility, 0, front + middle - u, left, u)], bonus: .05),
      ];

  /// Fills the right-hand column from front to back; one item takes up slack.
  List<_Zone> _stack(String key, List<(RoomType, double, double, String?)> items) {
    final lo = items.fold(0.0, (s, e) => s + e.$2), hi = items.fold(0.0, (s, e) => s + e.$3);
    if (lo > middle || hi < middle) return const [];
    var spare = middle - lo, t = front;
    final cells = <_Cell>[];
    for (final (type, min, max, owner) in items) {
      final d = min + math.min(spare, max - min);
      spare -= d - min;
      cells.add(_Cell(type, w - right, t, right, d, owner: owner));
      t += d;
    }
    return [_Zone(key, cells)];
  }

  static const _stair = (RoomType.stair, 7.0, 7.0, null);

  List<_Zone> groundRights() {
    if (right == 0) return [_Zone('-', const [])];
    const bath = (RoomType.bath, 4.5, 6.0, null), pooja = (RoomType.pooja, 4.0, 5.5, null), store = (RoomType.store, 3.5, 5.0, null);
    if (storeys) {
      return [
        ..._stack('Z', [_stair]),
        ..._stack('Zb', [_stair, bath]),
        ..._stack('Zo', [_stair, store]),
        if (b.pooja) ..._stack('Zp', [_stair, pooja]),
      ];
    }
    return [
      ..._stack('b', [(RoomType.bath, 4.5, 8, null)]),
      ..._stack('bo', [bath, store]),
      if (b.pooja) ..._stack('bbp', [(RoomType.bath, 4.5, 5.5, 'guest'), (RoomType.bath, 4.5, 5.5, null), pooja]),
      ..._stack('gb', [(RoomType.bath, 4.5, 6, 'guest'), (RoomType.store, 3.5, 5, null)]),
      ..._stack('bb', [(RoomType.bath, 4.5, 6, 'guest'), (RoomType.bath, 4.5, 6.5, null)]),
      if (b.pooja) ..._stack('pb', [pooja, bath]),
      if (b.pooja) ..._stack('gbp', [(RoomType.bath, 4.5, 6, 'guest'), pooja]),
      if (b.pooja) ..._stack('p', [(RoomType.pooja, 4, 9, null)]),
      if (right >= 9.5 && middle >= 9.5) _Zone('B', [_Cell(RoomType.bedroom, w - right, front, right, middle, tag: 'side')]),
      if (right >= 7.5) _Zone('Y', [_Cell(RoomType.study, w - right, front, right, middle)]),
    ];
  }

  // ---- The back, much the same on every floor ----

  List<_Zone> backs(String floor) {
    if (back == 0) return [_Zone('-', const [])];
    final out = <_Zone>[], t = front + middle;
    const lobby = 3.5;
    final deep = back - lobby;
    // Two bedrooms with a lobby and the baths between them.
    for (final m in const [5.0, 6.0, 8.5, 9.0, 10.0]) {
      final rest = w - m;
      for (final share in const [.5, .46, .54]) {
        final a = _half(rest * share), c = rest - a;
        if (a < 9.5 || c < 9.5 || a > 17 || c > 17) continue;
        final beds = [
          _Cell(RoomType.bedroom, 0, t, a, back, tag: 'a'),
          _Cell(RoomType.bedroom, a + m, t, c, back, tag: 'c'),
          _Cell(RoomType.passage, a, t, m, lobby),
        ];
        for (final own in const ['a', 'c', null]) {
          if (deep <= 10) out.add(_Zone('2${own ?? 'x'}', [...beds, _Cell(RoomType.bath, a, t + lobby, m, deep, owner: own)]));
          if (deep >= 9) {
            final near = _half(deep / 2);
            out.add(_Zone('2${own ?? 'x'}c', [
              ...beds,
              _Cell(RoomType.bath, a, t + lobby, m, near, owner: own == 'a' ? 'c' : null),
              _Cell(RoomType.bath, a, t + lobby + near, m, deep - near, owner: own ?? 'a'),
            ]));
          }
        }
        if (m >= 8.5) {
          final half = _half(m / 2);
          for (final (p, q) in const [('a', 'c'), ('a', null), (null, 'c')]) {
            out.add(_Zone('2${p ?? 'x'}${q ?? 'x'}', [
              ...beds,
              _Cell(RoomType.bath, a, t + lobby, half, deep, owner: p),
              _Cell(RoomType.bath, a + half, t + lobby, m - half, deep, owner: q),
            ]));
          }
          if (b.pooja && floor == 'g') {
            out.add(_Zone('2ap', [
              ...beds,
              _Cell(RoomType.bath, a, t + lobby, half, deep, owner: 'a'),
              _Cell(RoomType.pooja, a + half, t + lobby, m - half, deep),
            ]));
          }
        }
      }
    }
    // One bedroom, its bath, and a study or store in the other corner.
    for (final flip in const [false, true]) {
      for (final a in const [11.0, 12.0, 13.0, 14.5, 16.0]) {
        for (final m in const [5.0, 6.0, 7.0]) {
          final c = w - a - m;
          if (c != 0 && c < 6.5 || c > 13) continue;
          double at(double x, double wide) => flip ? w - x - wide : x;
          final bed = _Cell(RoomType.bedroom, at(0, a), t, a, back, tag: 'a');
          for (final own in const ['a', null]) {
            if (deep > 10) continue;
            out.add(_Zone('1${flip ? 'r' : 'l'}${own ?? 'x'}', [
              bed,
              _Cell(RoomType.passage, at(a, m), t, m, lobby),
              _Cell(RoomType.bath, at(a, m), t + lobby, m, deep, owner: own),
              if (c > 0) _Cell(RoomType.study, at(a + m, c), t, c, back),
            ]));
          }
        }
      }
    }
    return out;
  }

  // ---- Upper floors ----

  List<_Zone> upperFronts() {
    final out = <_Zone>[];
    const deep = 4.5;
    // Bedrooms at the front get a balcony where the room stays large enough.
    List<_Cell> bed(double x, double width, String tag, {required bool balcony}) => [
          if (balcony) _Cell(RoomType.balcony, x, 0, width, deep),
          _Cell(RoomType.bedroom, x, balcony ? deep : 0, width, balcony ? front - deep : front, tag: tag),
        ];
    out.add(_Zone('T', [_Cell(RoomType.balcony, 0, 0, w, front)], bonus: -.06));
    for (final wide in const [11.0, 12.0, 13.0, 14.5]) {
      if (w - wide < 6) continue;
      for (final balcony in [false, if (front - deep >= 10) true]) {
        out.add(_Zone('1t', [...bed(0, wide, 'p', balcony: balcony), _Cell(RoomType.balcony, wide, 0, w - wide, front)]));
      }
    }
    for (final share in const [.4, .45, .5, .55, .6]) {
      final a = _half(w * share), c = w - a;
      if (a < 10 || c < 10 || a > 17 || c > 17) continue;
      if (front - deep >= 10) {
        out.add(_Zone('2b', [...bed(0, a, 'p', balcony: true), ...bed(a, c, 'q', balcony: true)], bonus: .03));
        out.add(_Zone('2p', [...bed(0, a, 'p', balcony: true), ...bed(a, c, 'q', balcony: false)], bonus: .02));
      }
      out.add(_Zone('2', [...bed(0, a, 'p', balcony: false), ...bed(a, c, 'q', balcony: false)]));
    }
    return out;
  }

  List<_Zone> upperLefts() {
    final out = <_Zone>[_Zone('Y', [_Cell(RoomType.study, 0, front, left, middle)])];
    for (final d in const [4.5, 5.0, 5.5, 6.0]) {
      final rest = middle - d;
      final bath = _Cell(RoomType.bath, 0, front, left, d, owner: 'p');
      if (rest >= 4 && rest <= 6.5) {
        out.add(_Zone('bb', [bath, _Cell(RoomType.bath, 0, front + d, left, rest)]));
        out.add(_Zone('bo', [bath, _Cell(RoomType.store, 0, front + d, left, rest)]));
        out.add(_Zone('ba', [bath, _Cell(RoomType.bath, 0, front + d, left, rest, owner: 'a')]));
      }
      if (rest >= 6.5) out.add(_Zone('bY', [bath, _Cell(RoomType.study, 0, front + d, left, rest)]));
    }
    return out;
  }

  List<_Zone> upperRights() => [
        ..._stack('Z', [_stair]),
        ..._stack('Zb', [_stair, (RoomType.bath, 4.5, 6, null)]),
        ..._stack('Zc', [_stair, (RoomType.bath, 4.5, 6, 'c')]),
        ..._stack('Zo', [_stair, (RoomType.store, 3.5, 5, null)]),
      ];
}

/// What families look for in a home, each with how much it matters and how
/// well these rooms do, 0 to 1. [good] is said about homes that manage it.
List<(String good, double weight, double value)> familyRules(Brief b, List<List<Room>> floors, double x, double y, double w, double d) {
  final out = <(String, double, double)>[];
  void rule(String good, double weight, double value) => out.add((good, weight, value));
  Room? one(List<Room> l, RoomType t) => l.where((r) => r.type == t).firstOrNull;
  bool outer(Room r) => b.outline != null ? floors.any((f) => f.contains(r) && looksOut(f, r)) : r.x <= x + .01 && !b.noWindowsLeft || r.right >= x + w - .01 && !b.noWindowsRight || r.y <= y + .01 || r.front >= y + d - .01;
  double share(Iterable<Room> l, bool Function(Room) test) => l.isEmpty ? 1 : l.where(test).length / l.length;

  final g = floors.first, all = [for (final f in floors) ...f];
  final dining = one(g, RoomType.dining), kitchen = one(g, RoomType.kitchen), utility = one(g, RoomType.utility), living = one(g, RoomType.living);
  rule('Separate dining between living and kitchen', 3, dining == null ? 0 : 1);
  if (kitchen != null) {
    rule('Kitchen opens to the dining', 4, dining != null && touch(kitchen, dining) ? 1 : living != null && touch(kitchen, living) ? .4 : 0);
    rule('Kitchen on an outer wall, so smoke gets out', 2, outer(kitchen) ? 1 : 0);
    rule('Utility for washing beside the kitchen', 2, utility != null && touch(kitchen, utility) ? 1 : 0);
    rule('No toilet against the kitchen', 1, g.any((r) => r.type == RoomType.bath && touch(r, kitchen)) ? 0 : 1);
  }
  bool viaLobby(List<Room> f, Room r) => f.any((o) => (o.type == RoomType.passage || o.type == RoomType.lounge) && touch(o, r));
  final beds = all.where((r) => r.type == RoomType.bedroom), baths = all.where((r) => r.type == RoomType.bath);
  List<Room> floorOf(Room r) => floors.firstWhere((f) => f.contains(r));
  rule('Toilet that guests can use', 3, g.any((r) => r.type == RoomType.bath && r.owner == null) ? 1 : 0);
  rule('Bedrooms away from guests, off a lobby', 3, share(beds, (r) => viaLobby(floorOf(r), r)));
  rule('Toilet doors out of sight of the living and dining', 2, share(baths, (r) => r.owner != null || viaLobby(floorOf(r), r)));
  rule('Every bathroom has a window', 2, share(baths, outer));
  if (floors.length > 1 && b.bedrooms >= 2) {
    rule('Ground-floor bedroom for parents or guests', 3, g.any((r) => r.type == RoomType.bedroom) ? 1 : 0);
  }
  if (floors.length > 1) rule('Family lounge upstairs', 1.5, share(floors.skip(1).where((f) => f.isNotEmpty).map((f) => f.first), (r) => floorOf(r).any((o) => o.type == RoomType.lounge && o.area >= 70)));
  if (b.bathrooms > floors.length && beds.isNotEmpty) {
    rule('Main bedroom has its own bathroom', 2, _mainBed(all, beds) ? 1 : 0);
  }
  final pooja = one(g, RoomType.pooja);
  if (pooja != null) rule('Pooja room apart from the toilets', 1.5, g.any((r) => r.type == RoomType.bath && touch(r, pooja)) ? 0 : 1);
  rule('Every room has a clear use', 2, 1 / math.max(1, all.where((r) => r.type == RoomType.study || r.type == RoomType.store).length - floors.length + 1));
  if (!b.isFlat) rule('Sit-out at the front door', 1, g.any((r) => r.type == RoomType.sitout) ? 1 : 0);
  return out;
}

bool _mainBed(List<Room> all, Iterable<Room> beds) {
  final big = beds.reduce((a, b) => b.area > a.area ? b : a).area;
  return beds.any((r) => r.area > big * .85 && all.any((o) => o.owner == r.id && o.type == RoomType.bath));
}

/// How well a home suits a family, 0 to 100.
double familyScore(Brief b, List<List<Room>> floors, double x, double y, double w, double d) {
  final rules = familyRules(b, floors, x, y, w, d);
  return 100 * rules.fold(0.0, (s, r) => s + r.$2 * r.$3) / rules.fold(0.0, (s, r) => s + r.$2);
}

/// Reasons to like a plan, the weightiest first.
List<String> highlights(HomePlan p) => ([
      for (final r in familyRules(p.brief, [for (final f in p.floors) f.rooms], p.bx, p.by, p.bw, p.bd))
        if (r.$3 >= .99) r,
    ]..sort((a, b) => b.$2.compareTo(a.$2)))
        .map((r) => r.$1)
        .toList();

// ---- Plots 14 to 21 feet wide ----

/// Rooms one behind the other: living, then dining beside the stairs, then
/// kitchen, with a bedroom at the back. Stairs are entered from the front.
Iterable<(List<List<Room>>, String)> _narrow(Brief b, double w, double d, {required bool porch}) sync* {
  final storeys = b.floors > 1, best = <String, (double, List<_Floor>)>{};
  for (final back in const [0.0, 10.0, 11.0, 12.0, 13.5]) {
    for (final third in const [7.0, 7.5, 8.5, 9.5, 11.0]) {
      for (final middle in storeys ? const [10.0, 11.0, 12.0] : const [8.0, 9.0, 10.0, 11.5]) {
        final front = _half(d - back - third - middle);
        if (front < 10 || front > 20) continue;
        final s = _Slim(b, w, front, middle, third, back);
        final grounds = _pile([_trim(s.fronts(porch)), _trim(s.middles()), _trim(s.thirds()), _trim(s.backs())]);
        if (!storeys) {
          final f = grounds[(b.bedrooms, b.bathrooms, b.pooja)];
          if (f != null) _keep(best, [f]);
          continue;
        }
        if (w < 14.5) continue;
        final uppers = _pile([_trim(s.upperFronts()), _trim(s.upperMiddles()), _trim(s.upperBacks())]);
        for (final g in grounds.entries) {
          final (gBeds, gBaths, pooja) = g.key;
          if (pooja != b.pooja || gBaths < 1) continue;
          final beds = b.bedrooms - gBeds, baths = b.bathrooms - gBaths;
          if (b.floors == 2) {
            final u = uppers[(beds, baths, false)];
            if (u != null) _keep(best, [g.value, u]);
          } else {
            for (final u in uppers.entries) {
              final other = uppers[(beds - u.key.$1, baths - u.key.$2, false)];
              if (other != null && u.key.$1 >= beds - u.key.$1) _keep(best, [g.value, u.value, other]);
            }
          }
        }
      }
    }
  }
  for (final e in best.entries) {
    yield ([for (final (level, f) in e.value.$2.indexed) _rooms(f, level, d, side: 0)], 'slim${e.key}');
  }
}

/// Every sound pile of bands, best first for each count of rooms.
Map<(int, int, bool), _Floor> _pile(List<List<_Zone>> bands) {
  final out = <(int, int, bool), _Floor>{};
  void add(int i, List<_Zone> zones) {
    if (i < bands.length) {
      for (final z in bands[i]) {
        add(i + 1, [...zones, z]);
      }
      return;
    }
    var sum = 0.0, weight = 0.0, bonus = 0.0, beds = 0, baths = 0, shrines = 0;
    for (final z in zones) {
      sum += z.sum;
      weight += z.weight;
      bonus += z.bonus;
      beds += z.beds;
      baths += z.baths;
      if (z.pooja) shrines++;
    }
    if (shrines > 1 || weight == 0) return;
    final key = (beds, baths, shrines == 1), q = sum / weight + bonus, old = out[key];
    if (old == null || q > old.quality && _sound(zones)) {
      if (old != null || _sound(zones)) out[key] = _Floor(zones, q);
    }
  }

  add(0, const []);
  return out;
}

class _Slim {
  _Slim(this.b, this.w, this.front, this.middle, this.third, this.back);
  final Brief b;
  final double w, front, middle, third, back;
  static const stair = 7.0, hall = 3.5;
  bool get storeys => b.floors > 1;

  List<_Zone> fronts(bool porch) {
    final out = <_Zone>[], open = b.isFlat ? RoomType.balcony : RoomType.sitout;
    if (porch) {
      if (w < 19.5 || front < 14.5) return out;
      final deep = front - 16 >= 3.5 ? 16.0 : front;
      return [
        _Zone('P', [
          _Cell(RoomType.parking, w - 9.5, 0, 9.5, deep),
          if (deep < front) _Cell(RoomType.store, w - 9.5, deep, 9.5, front - deep),
          _Cell(RoomType.living, 0, 0, w - 9.5, front),
        ]),
        if (front >= 15)
          _Zone('Ps', [
            _Cell(RoomType.parking, w - 9.5, 0, 9.5, deep),
            if (deep < front) _Cell(RoomType.store, w - 9.5, deep, 9.5, front - deep),
            _Cell(open, 0, 0, w - 9.5, 4.5),
            _Cell(RoomType.living, 0, 4.5, w - 9.5, front - 4.5),
          ], bonus: .03),
      ];
    }
    out.add(_Zone('L', [_Cell(RoomType.living, 0, 0, w, front)]));
    for (final o in const [4.0, 5.0]) {
      if (front - o >= 9.5) out.add(_Zone('Ls', [_Cell(open, 0, 0, w, o), _Cell(RoomType.living, 0, o, w, front - o)], bonus: .03));
    }
    return out;
  }

  List<_Zone> middles() {
    if (storeys) {
      return [
        _Zone('Z', [_Cell(RoomType.stair, 0, front, stair, middle), _Cell(RoomType.dining, stair, front, w - stair, middle)]),
      ];
    }
    final out = <_Zone>[_Zone('D', [_Cell(RoomType.dining, 0, front, w, middle)])];
    for (final c in const [5.0, 6.0]) {
      if (w - c < 8) continue;
      final dining = _Cell(RoomType.dining, c, front, w - c, middle);
      if (middle <= 9) out.add(_Zone('Db', [_Cell(RoomType.bath, 0, front, c, middle), dining]));
      if (b.pooja && middle <= 9) out.add(_Zone('Dp', [_Cell(RoomType.pooja, 0, front, c, middle), dining]));
      if (middle >= 8.5) {
        final deep = _half(middle * .55);
        out
          ..add(_Zone('Dbo', [_Cell(RoomType.store, 0, front, c, middle - deep), _Cell(RoomType.bath, 0, front + middle - deep, c, deep), dining]))
          ..addAll([if (b.pooja) _Zone('Dpb', [_Cell(RoomType.pooja, 0, front, c, middle - deep), _Cell(RoomType.bath, 0, front + middle - deep, c, deep), dining])]);
      }
    }
    return out;
  }

  /// The kitchen, beside the way through to the back.
  List<_Zone> thirds() {
    final t = front + middle, out = <_Zone>[];
    if (back == 0) {
      for (final u in const [4.5, 5.0, 6.0]) {
        final k = w - u;
        if (k < 8) continue;
        out
          ..add(_Zone('Kb', [_Cell(RoomType.bath, 0, t, u, third), _Cell(RoomType.kitchen, u, t, k, third)]))
          ..add(_Zone('Ku', [_Cell(RoomType.kitchen, u, t, k, third), _Cell(RoomType.utility, 0, t, u, third)]));
        if (k - 4.5 >= 8 && storeys) {
          out.add(_Zone('Kub', [
            _Cell(RoomType.bath, 0, t, u, third),
            _Cell(RoomType.kitchen, u, t, k - 4.5, third),
            _Cell(RoomType.utility, w - 4.5, t, 4.5, third),
          ], bonus: .05));
        }
      }
      return out;
    }
    final k = w - hall;
    out.add(_Zone('K', [_Cell(RoomType.passage, k, t, hall, third), _Cell(RoomType.kitchen, 0, t, k, third)]));
    for (final u in const [4.0, 4.5]) {
      if (k - u >= 7.5) {
        out.add(_Zone('KU', [
          _Cell(RoomType.passage, k, t, hall, third),
          _Cell(RoomType.kitchen, u, t, k - u, third),
          _Cell(RoomType.utility, 0, t, u, third),
        ], bonus: .05));
      }
    }
    return out;
  }

  List<_Zone> backs() => back == 0 ? [_Zone('-', const [])] : _rear(front + middle + third, back);

  /// A bedroom beside its lobby and bathrooms, which stand on the right.
  List<_Zone> _rear(double t, double deep) {
    final out = <_Zone>[];
    for (final m in const [4.5, 5.0, 6.0]) {
      if (w - m < 9.5) continue;
      final x = w - m, bed = _Cell(RoomType.bedroom, 0, t, x, deep, tag: 'a');
      out
        ..add(_Zone('Bb', [_Cell(RoomType.passage, x, t, m, hall), _Cell(RoomType.bath, x, t + hall, m, deep - hall), bed]))
        ..add(_Zone('Ba', [_Cell(RoomType.passage, x, t, m, hall), _Cell(RoomType.bath, x, t + hall, m, deep - hall, owner: 'a'), bed]));
      if (deep - hall >= 9) {
        final half = _half((deep - hall) / 2);
        out.add(_Zone('Bab', [
          _Cell(RoomType.passage, x, t, m, hall),
          _Cell(RoomType.bath, x, t + hall, m, half),
          _Cell(RoomType.bath, x, t + hall + half, m, deep - hall - half, owner: 'a'),
          bed,
        ]));
      }
    }
    return out;
  }

  // Upstairs: a bedroom at the front, a lobby at the head of the stairs, and
  // a bedroom at the back.

  List<_Zone> upperFronts() {
    final out = <_Zone>[], lobby = _Cell(RoomType.passage, 0, front - hall, w, hall), deep = front - hall;
    out.add(_Zone('T', [_Cell(RoomType.balcony, 0, 0, w, front - 9.5 >= 4 ? front - 9.5 : 4), _Cell(RoomType.lounge, 0, front - 9.5 >= 4 ? front - 9.5 : 4, w, front - 9.5 >= 4 ? 9.5 : front - 4)]));
    for (final m in const [0.0, 5.0, 6.0]) {
      final wide = w - m;
      if (wide < 9.5 || wide > 17) continue;
      final own = m > 0;
      for (final o in const [0.0, 4.0, 5.0]) {
        if (deep - o < 9.5) continue;
        out.add(_Zone(own ? 'Fb' : 'F', [
          if (o > 0) _Cell(RoomType.balcony, 0, 0, w, o),
          _Cell(RoomType.bedroom, m, o, wide, deep - o, tag: 'p'),
          if (own) _Cell(RoomType.bath, 0, o, m, deep - o, owner: 'p'),
          lobby,
        ], bonus: o > 0 ? .03 : 0));
      }
    }
    return out;
  }

  List<_Zone> upperMiddles() {
    final out = <_Zone>[], z = _Cell(RoomType.stair, 0, front, stair, middle), rest = w - stair;
    if (rest >= 8) {
      final b1 = rest - hall;
      if (b1 >= 4.5 && middle <= 11) {
        out.add(_Zone('Zpb', [z, _Cell(RoomType.passage, stair, front, hall, middle), _Cell(RoomType.bath, stair + hall, front, b1, _half(middle / 2)), _Cell(RoomType.store, stair + hall, front + _half(middle / 2), b1, middle - _half(middle / 2))]));
        out.add(_Zone('Zpbb', [z, _Cell(RoomType.passage, stair, front, hall, middle), _Cell(RoomType.bath, stair + hall, front, b1, _half(middle / 2)), _Cell(RoomType.bath, stair + hall, front + _half(middle / 2), b1, middle - _half(middle / 2), owner: 'a')]));
      }
    }
    out.add(_Zone('Zl', [z, _Cell(RoomType.lounge, stair, front, rest, middle)]));
    return out;
  }

  /// The space over the kitchen and rear bedroom. The way in is on the right.
  List<_Zone> upperBacks() {
    final t = front + middle, deep = third + back, out = <_Zone>[];
    if (deep <= 17) out.addAll(_rear(t, deep));
    // A long back leaves room for a terrace or a study behind the lobby.
    for (final o in const [5.0, 6.0, 8.0, 9.5]) {
      if (deep - o < 10 || deep - o > 15) continue;
      for (final z in _rear(t, deep - o)) {
        out.add(_Zone('${z.key}t', [
          ...z.cells,
          _Cell(RoomType.balcony, 0, t + deep - o, w, o),
        ]));
      }
    }
    return out;
  }
}
