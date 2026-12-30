/// Looks for the things people regret after building: small rooms, little
/// daylight, no storage. Sizes follow common Indian building rules, which
/// differ a little from city to city.
library;

import 'dart:math' as math;

import 'design.dart';
import 'furnish.dart';
import 'models.dart';

class Check {
  const Check(this.ok, this.title, this.detail);
  final bool ok;
  final String title, detail;
}

List<Check> homeChecks(HomePlan p) {
  final out = <Check>[];
  void add(List<String> bad, String good, String title, String why) =>
      out.add(bad.isEmpty ? Check(true, good, '') : Check(false, title, '${bad.join(', ')}. $why'));
  final rooms = [for (final f in p.floors) for (final r in f.rooms) (f, r)];
  String at(FloorPlan f, Room r) => p.floors.length > 1 ? '${r.name} (${f.level == 0 ? 'ground' : 'floor ${f.level}'})' : r.name;
  (double, double) inner(Room r) => (r.w - .5, r.d - .5);
  bool small(Room r, double area, double width) {
    final (w, d) = inner(r);
    return w * d < area - .5 || math.min(w, d) < width - .05;
  }

  for (final a in advice(p)) {
    out.add(Check(false, a, 'Open Edit to fix this.'));
  }
  add([for (final (f, r) in rooms) if ((r.type == RoomType.bedroom || r.type == RoomType.living) && small(r, 102, 7.9)) at(f, r)],
      'Bedrooms and living room are large enough', 'Small rooms', 'Many cities ask for about 100 sq ft, and 8 ft on the short side.');
  add([for (final (f, r) in rooms) if (r.type == RoomType.kitchen && small(r, 54, 5.9)) at(f, r)],
      'The kitchen is large enough', 'Small kitchen', 'Plan at least 54 sq ft, and 6 ft on the short side.');
  add([for (final (f, r) in rooms) if (r.type == RoomType.bath && small(r, 20, 3.5)) at(f, r)],
      'Bathrooms are large enough', 'Small bathroom', 'Plan at least 20 sq ft for a bath with a toilet.');

  final dim = <String>[], airless = <String>[], crossed = <String>[];
  for (final (f, r) in rooms) {
    var glass = 0.0;
    final sides = <String>{};
    for (final w in f.walls) {
      if (w.a != r.id && w.b != r.id) continue;
      for (final o in w.openings) {
        if (o.kind != OpeningKind.window && o.kind != OpeningKind.slider) continue;
        glass += o.width * (o.head - o.sill);
        sides.add('${w.vertical}${w.at}');
      }
    }
    if (r.type.habitable && glass > 0 && glass < r.area * .1) dim.add(at(f, r));
    if (r.type == RoomType.bath && glass == 0) airless.add(at(f, r));
    if (r.type.habitable && sides.length > 1) crossed.add(at(f, r));
  }
  add(dim, 'Windows are large enough for daylight', 'Small windows', 'Window area of a tenth of the floor or more gives good light. Make the windows wider.');
  add(airless, 'Every bathroom has a window', 'Bathroom without a window', 'Add a small high window, or an exhaust fan with a duct.');
  out.add(crossed.isEmpty
      ? const Check(false, 'No room has windows on two sides', 'Windows on two walls let the breeze through and cut fan and AC use.')
      : Check(true, 'Cross breeze in ${crossed.join(', ')}', ''));

  final bare = <String>[];
  for (final (f, r) in rooms) {
    if (r.type != RoomType.bedroom) continue;
    final has = f.furniture.any((i) => const {'wardrobe', 'drawers', 'cabinet'}.contains(i.type) && roomAt(f, i.x, i.y)?.id == r.id);
    if (!has && !f.rooms.any((o) => o.owner == r.id && o.type == RoomType.dressing)) bare.add(at(f, r));
  }
  add(bare, 'Every bedroom has a wardrobe', 'No wardrobe', 'Lack of storage is a common regret. Add a wardrobe or a dressing area.');
  if (!rooms.any((e) => e.$2.type == RoomType.utility || e.$2.type == RoomType.balcony || e.$2.type == RoomType.store) && rooms.any((e) => e.$2.type == RoomType.kitchen)) {
    out.add(const Check(false, 'No utility, balcony or store', 'Think about where washing, drying and bulk storage will go.'));
  }
  final clash = <String>[];
  for (final (f, r) in rooms) {
    if (r.type != RoomType.bath) continue;
    for (final w in f.walls) {
      final other = f.room(w.a == r.id ? w.b : w.b == r.id ? w.a : null);
      if (other != null && const {RoomType.kitchen, RoomType.pooja, RoomType.dining}.contains(other.type) && w.openings.any((o) => o.walkable)) clash.add('${r.name} opens to ${other.name}');
    }
  }
  add(clash, 'No toilet opens to the kitchen, dining or pooja', 'Toilet door', 'Most families prefer this door on a passage.');
  return out;
}
