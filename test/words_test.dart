import 'package:delear/core/design.dart';
import 'package:delear/core/dxf.dart';
import 'package:delear/core/edit.dart' show allReachable;
import 'package:delear/core/generator.dart';
import 'package:delear/core/models.dart';
import 'package:delear/core/words.dart';
import 'package:flutter_test/flutter_test.dart';

import 'generator_test.dart' show cases;

void main() {
  final plans = {for (final e in cases.entries) e.key: generateLayouts(e.value).plans.first};
  final house = plans['30x40 house']!;
  Room? room(HomePlan p, RoomType t) => [for (final f in p.floors) for (final r in f.rooms) r].where((r) => r.type == t).firstOrNull;
  int count(HomePlan p, String type) => [for (final f in p.floors) for (final i in f.furniture) i].where((i) => i.type == type).length;

  test('prints what common requests do', () {
    for (final t in [
      ...wordExamples, 'rasoi badi karo', 'kitchen ko bada karo', 'hall me neela rang karo', 'make bedroom 1 smaller', 'add one more floor', 'remove top floor', 'add a sofa in living room',
      'remove sofa', 'light green walls in kitchen', 'marble floor everywhere', 'wooden ceiling in living room', 'paint the whole house cream', 'add window in bedroom', 'make window bigger in kitchen',
      'bedroom me ac lagao', 'open kitchen', 'kitchen 10x8', 'paint house front yellow', 'front simple', 'add bathroom', 'hello', '', 'make kitchen bigger and paint bedroom pink', 'bathroom hatao',
      'study banao', 'add balcony', 'rearrange the living room', 'change floor of kitchen to granite', 'add tv unit in bedroom', 'make the parking smaller', 'add wooden floor in bedroom', 'add ceiling fan',
      'put a carpet in the living room', 'remove the wall between kitchen and dining', 'make bathroom bigger by 2 feet', 'dining table hatao', 'ek kamra aur chahiye', 'delete bedroom 2', 'move the kitchen to the front', 'remove the window in kitchen', 'remove shelf from kitchen', 'remove blue paint from bedroom', 'kitchen hatao', 'add wooden flooring to the study', 'remove window from bedroom', 'store room chahiye',
    ]) {
      final r = follow(house, 0, t);
      // ignore: avoid_print
      print('${r.plan == null ? '-' : '+'} "$t" => ${r.answer}');
    }
  });

  test('typed changes do what they say', () {
    final kitchen = room(house, RoomType.kitchen)!;
    for (final t in ['Make the kitchen bigger', 'rasoi badi karo', 'KITCHEN KO BADA KARO!']) {
      expect(room(follow(house, 0, t).plan!, RoomType.kitchen)!.area, greaterThan(kitchen.area), reason: t);
    }
    final blue = follow(house, 0, 'hall me light blue paint karo').plan!;
    expect(room(blue, RoomType.living)!.walls, isNotNull);
    expect(room(blue, RoomType.kitchen)!.walls, room(house, RoomType.kitchen)!.walls);
    expect(count(follow(house, 0, 'Hall me jhoola lagao').plan!, 'swing'), count(house, 'swing') + 1);
    expect(room(follow(house, 0, 'starry ceiling in the living room').plan!, RoomType.living)!.ceiling, 'stars');
    expect(follow(house, 0, 'haveli front').plan!.brief.elevation, 'arches');
    final both = follow(house, 0, 'paint kitchen yellow, wooden floor in living room').plan!;
    expect(room(both, RoomType.kitchen)!.walls, isNotNull);
    expect(room(both, RoomType.living)!.floor, isNotNull);
    for (final t in ['', 'hello', 'qwerty the blorb']) {
      expect(follow(house, 0, t).plan, isNull, reason: t);
      expect(follow(house, 0, t).answer, isNotEmpty);
    }
  });

  test('removing one thing never removes a room around it', () {
    final names = [for (final r in house.floors.first.rooms) r.name];
    for (final t in ['remove the wall between kitchen and dining', 'remove window in kitchen', 'remove shelf from kitchen', 'remove the paint from bedroom', 'remove the door of kitchen', 'remove the fan in bedroom', 'kitchen se sofa hatao', 'remove kitchen and dining wall', 'remove tiles in kitchen']) {
      final p = follow(house, 0, t).plan;
      if (p != null) expect([for (final r in p.floors.first.rooms) r.name], names, reason: t);
    }
    expect(room(follow(house, 0, 'kitchen hatao').plan!, RoomType.kitchen), isNull);
  });

  test('a room is made from a larger one when nothing is free', () {
    for (final (t, type) in [('add a pooja room', RoomType.pooja), ('store room chahiye', RoomType.store), ('add bathroom', RoomType.bath)]) {
      final p = follow(house, 0, t).plan!;
      expect(p.floors.first.rooms.where((r) => r.type == type).length, house.floors.first.rooms.where((r) => r.type == type).length + 1, reason: t);
      expect(allReachable(p.floors.first), isTrue);
    }
  });

  test('no request breaks a home', () {
    for (final MapEntry(key: name, value: plan) in plans.entries) {
      for (final t in [...wordExamples, 'remove kitchen', 'add bedroom', 'bedroom 30 by 30', 'make living smaller', 'add floor', 'remove floor', 'open kitchen', 'add door in bedroom']) {
        final next = follow(plan, 0, t).plan;
        if (next == null) continue;
        for (final f in next.floors) {
          for (final a in f.rooms) {
            expect(inPlot(next.brief, a), isTrue, reason: '$name: $t puts ${a.name} outside');
            for (final b in f.rooms) {
              if (a != b) expect(a.overlaps(b), isFalse, reason: '$name: $t, ${a.name} over ${b.name}');
            }
          }
        }
      }
    }
  });

  test('fronts and ceilings are kept', () {
    final id = room(house, RoomType.living)!.id;
    final p = ceilRoom(house.withBrief(house.brief.elevated('jaali')), 0, id, 'wood');
    expect(p.toJson()['elevation'], 'jaali');
    expect(Brief.fromJson(p.brief.toJson()).elevation, 'jaali');
    expect(p.brief.fronted('#ffffff', null).elevation, 'jaali');
    expect(p.brief.elevated(null).elevation, isNull);
    expect(Room.fromJson(p.floors.first.room(id)!.toJson()).ceiling, 'wood');
    expect(ceilRoom(p, 0, id, null).floors.first.room(id)!.ceiling, isNull);
    expect(ceilRoom(p, 0, id, 'round', everywhere: true).floors.expand((f) => f.rooms).every((r) => r.ceiling == 'round'), isTrue);
  });

  test('the CAD file is well formed and to scale', () {
    for (final MapEntry(key: name, value: plan) in plans.entries) {
      final lines = toDxf(plan).trimRight().split('\n');
      expect(lines.length.isEven, isTrue, reason: name);
      var open = 0, shapes = 0, widest = 0.0;
      final layers = <String>{}, sections = <String>[];
      for (var i = 0; i < lines.length; i += 2) {
        final code = int.parse(lines[i]), value = lines[i + 1];
        if (code == 0) {
          if (value == 'SECTION') open++;
          if (value == 'ENDSEC') open--;
          if (value == 'POLYLINE') shapes++;
          if (value == 'SEQEND') shapes--;
        }
        if (code == 2) sections.add(value);
        if (code == 8) layers.add(value);
        if (const {10, 11, 20, 21, 40, 50, 51}.contains(code)) expect(double.parse(value).isFinite, isTrue);
        if (code == 10 && lines[i - 1] == 'PLOT') widest = double.parse(value) > widest ? double.parse(value) : widest;
        expect(value.codeUnits.every((c) => c < 128), isTrue);
      }
      expect((open, shapes), (0, 0));
      expect(sections, containsAll(['HEADER', 'TABLES', 'ENTITIES']));
      expect(layers, containsAll(['PLOT', 'WALLS', 'DOORS', 'WINDOWS', 'FURNITURE', 'TEXT', 'DIMENSIONS']));
      expect(sections, containsAll(layers));
      expect(widest, closeTo(((plan.floors.length - 1) * (plan.brief.width + 15) + plan.brief.width) * 304.8, 1), reason: name);
      expect(lines.last, 'EOF');
      // The main door opens into the home: its leaf lies further from the road.
      for (final w in plan.floors.first.walls.where((w) => !w.vertical)) {
        for (final o in w.openings.where((o) => o.kind == OpeningKind.entrance)) {
          final hinge = ((plan.brief.depth - w.at) * 304.8).toStringAsFixed(1), x = ((w.from + o.from) * 304.8).toStringAsFixed(1);
          final leaf = [for (var i = 0; i + 11 < lines.length; i += 2) if (lines[i + 1] == 'LINE' && lines[i + 3] == 'DOORS' && lines[i + 5] == x && lines[i + 7] == hinge) double.parse(lines[i + 11])];
          expect(leaf.single, greaterThan(double.parse(hinge)), reason: name);
        }
      }
    }
  });
}
