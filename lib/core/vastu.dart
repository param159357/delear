/// What common Vastu guidance says about each room of a plan.
library;

import 'dart:math' as math;

import 'design.dart';
import 'generator.dart';
import 'models.dart';

enum Verdict { good, fair, poor }

class VastuNote {
  const VastuNote(this.what, this.zone, this.verdict, this.why, {this.level = 0, this.room});
  final String what, zone, why;
  final Verdict verdict;
  final int level;
  final String? room;
}

/// A swap of two rooms that would bring the home closer to the guidance.
class VastuFix {
  const VastuFix(this.text, this.plan, this.gain);
  final String text;
  final HomePlan plan;
  final int gain;
}

const zones = ['North', 'North-east', 'East', 'South-east', 'South', 'South-west', 'West', 'North-west'];
const _n = 0, _ne = 1, _e = 2, _se = 3, _s = 4, _sw = 5, _w = 6, _nw = 7;

// The best places, the ones to avoid, and why.
const _rules = <String, (Set<int>, Set<int>, String)>{
  'kitchen': ({_se}, {_ne, _sw, _n}, 'South-east is the fire corner and suits the kitchen best. North-west is the usual second choice.'),
  'pooja': ({_ne, _e, _n}, {_s, _sw, _se}, 'North-east is the usual place for prayer, with East and North close behind.'),
  'master': ({_sw, _s, _w}, {_ne, _se}, 'South-west is the settled corner, kept for the head of the family.'),
  'bedroom': ({_w, _nw, _s, _sw}, {_ne, _se}, 'West, North-west and South suit bedrooms for children and guests.'),
  'living': ({_n, _ne, _e}, {_sw}, 'North, North-east and East bring morning light to where guests sit.'),
  'bath': ({_nw, _w}, {_ne, _sw}, 'North-west and West suit bathrooms. The North-east is kept clean and open.'),
  'dining': ({_w, _e}, {_sw}, 'West and East are preferred, close to the kitchen.'),
  'stair': ({_sw, _s, _w}, {_ne}, 'Stairs are heavy, so they go to the South, West or South-west.'),
  'study': ({_ne, _n, _e, _w}, {_s, _sw}, 'East, North and West help with study.'),
  'store': ({_sw, _s, _w, _nw}, {_ne}, 'Heavy storage belongs in the South or West.'),
  'parking': ({_nw, _se}, {_ne, _sw}, 'North-west and South-east suit vehicles.'),
};

/// The compass zone of a point in the building, 0 for north and on clockwise.
int zoneAt(HomePlan p, double x, double y) {
  final dx = (x - p.bx - p.bw / 2) / p.bw, dy = (y - p.by - p.bd / 2) / p.bd;
  return ((bearingOf(dx, dy, p.brief.facing) + 22.5) % 360) ~/ 45;
}

/// Whether a room sits over the centre of the home, the Brahmasthan.
bool atCentre(HomePlan p, Room r) => (r.cx - p.bx - p.bw / 2).abs() < p.bw / 6 && (r.cy - p.by - p.bd / 2).abs() < p.bd / 6;

List<VastuNote> vastuNotes(HomePlan p) {
  final out = <VastuNote>[];
  final entrance = [for (final w in p.floors.first.walls) if (w.openings.any((o) => o.kind == OpeningKind.entrance)) w].firstOrNull;
  if (entrance != null) {
    final outward = entrance.vertical ? (p.floors.first.room(entrance.a)?.type.openAir ?? true ? (-1.0, 0.0) : (1.0, 0.0)) : (p.floors.first.room(entrance.a)?.type.openAir ?? true ? (0.0, -1.0) : (0.0, 1.0));
    final z = ((bearingOf(outward.$1, outward.$2, p.brief.facing) + 22.5) % 360) ~/ 45;
    out.add(VastuNote('Main door', zones[z], const {_n, _ne, _e}.contains(z) ? Verdict.good : const {_s, _sw}.contains(z) ? Verdict.poor : Verdict.fair,
        'Doors facing North, North-east or East are preferred. Other directions are common too: many families add a threshold or a toran.'));
  }
  for (final f in p.floors) {
    Room? master;
    for (final r in f.rooms) {
      if (r.type == RoomType.bedroom && (master == null || r.area > master.area)) master = r;
    }
    for (final r in f.rooms) {
      final key = switch (r.type) {
        RoomType.bedroom => r == master ? 'master' : 'bedroom',
        RoomType.living || RoomType.lounge => 'living',
        RoomType.utility || RoomType.dressing || RoomType.passage || RoomType.balcony || RoomType.sitout => null,
        final t => t.name,
      };
      final rule = _rules[key];
      if (rule == null) continue;
      final z = zoneAt(p, r.cx, r.cy);
      if (atCentre(p, r) && const {RoomType.bath, RoomType.stair, RoomType.store, RoomType.kitchen}.contains(r.type)) {
        out.add(VastuNote(r.name, 'Centre', Verdict.poor, 'The centre of the home is best left open, without toilets, stairs or heavy things.', level: f.level, room: r.id));
        continue;
      }
      out.add(VastuNote(r.name, atCentre(p, r) ? 'Centre' : zones[z],
          atCentre(p, r) || !rule.$1.contains(z) && !rule.$2.contains(z) ? Verdict.fair : rule.$1.contains(z) ? Verdict.good : Verdict.poor, rule.$3, level: f.level, room: r.id));
    }
  }
  return out;
}

const _marks = {Verdict.good: 1.0, Verdict.fair: .6, Verdict.poor: 0.0};

/// 0 to 100, from the same verdicts the report shows.
int vastuScore(HomePlan p) {
  var sum = 0.0, all = 0.0;
  for (final n in vastuNotes(p)) {
    final r = p.floors[n.level].room(n.room), k = r == null || r.type == RoomType.kitchen || r.type == RoomType.pooja ? 2.0 : 1.0;
    sum += _marks[n.verdict]! * k;
    all += k;
  }
  return all == 0 ? 0 : (100 * sum / all).round();
}

/// The swaps that help most, tried out for real so that none leaves a room without a door.
List<VastuFix> vastuFixes(HomePlan p) {
  final now = vastuScore(p), wrong = advice(p).length, out = <VastuFix>[], tried = <String>{};
  const fixed = {RoomType.bath, RoomType.stair, RoomType.passage, RoomType.parking, RoomType.balcony, RoomType.sitout, RoomType.dressing};
  for (final n in vastuNotes(p)) {
    final f = p.floors[n.level], r = f.room(n.room);
    if (r == null || n.verdict == Verdict.good || fixed.contains(r.type)) continue;
    for (final o in f.rooms) {
      final ratio = o.area / r.area;
      if (o.id == r.id || o.type == r.type || fixed.contains(o.type) || ratio < .6 || ratio > 1.7) continue;
      // A bedroom with its own bath stays beside it.
      if (f.rooms.any((b) => b.owner == r.id || b.owner == o.id)) continue;
      if (!tried.add(([r.id, o.id, '${n.level}']..sort()).join())) continue;
      final next = swapRooms(p, n.level, r.id, o.id);
      if (next == null) continue;
      final gain = vastuScore(next) - now;
      if (gain < 3 || advice(next).length > wrong) continue;
      out.add(VastuFix('Swap ${r.name} and ${o.name}', next, gain));
    }
  }
  out.sort((a, b) => b.gain.compareTo(a.gain));
  return out.sublist(0, math.min(3, out.length));
}
