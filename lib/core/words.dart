/// Changes to a home written in everyday words, in English or Hindi written
/// with English letters: "make the kitchen bigger", "hall me sofa lagao".
///
/// It works on the phone from lists of words, so it needs no internet.
library;

import 'design.dart';
import 'edit.dart';
import 'looks.dart';
import 'models.dart';

/// What came of a request. Without a [plan], [answer] says why.
typedef Followed = ({HomePlan? plan, int level, String answer});

const wordExamples = [
  'Make the kitchen bigger', 'Master bedroom 14 by 12', 'Paint the living room light blue', 'Add a pooja room', 'Wooden floor in bedrooms',
  'Hall me jhoola lagao', 'Swap kitchen and study', 'Starry ceiling in the bedroom', 'Haveli front', 'Make the kitchen window bigger', 'Remove the study',
];

const _hindi = {
  'rasoi': 'kitchen', 'kichen': 'kitchen', 'kitchan': 'kitchen', 'baithak': 'living', 'hall': 'living', 'drawing': 'living', 'mandir room': 'pooja room', 'puja': 'pooja', 'prayer': 'pooja',
  'kamra': 'bedroom', 'kamre': 'bedroom', 'bed room': 'bedroom', 'shayan kaksh': 'bedroom', 'snanghar': 'bathroom', 'gusalkhana': 'bathroom', 'latrine': 'bathroom', 'washroom': 'bathroom',
  'bada': 'bigger', 'badi': 'bigger', 'bade': 'bigger', 'badha': 'bigger', 'badhao': 'bigger', 'chhota': 'smaller', 'chota': 'smaller', 'choti': 'smaller', 'chhoti': 'smaller', 'ghatao': 'smaller',
  'hatao': 'remove', 'hata': 'remove', 'nikalo': 'remove', 'nikal': 'remove', 'lagao': 'add', 'laga': 'add', 'jodo': 'add', 'banao': 'add', 'rakho': 'add', 'rakh': 'add', 'dalo': 'add', 'chahiye': 'add',
  'rang': 'paint', 'khidki': 'window', 'darwaza': 'door', 'darwaja': 'door', 'deewar': 'wall', 'diwar': 'wall', 'farsh': 'floor', 'chhat': 'ceiling', 'manzil': 'storey',
  'lal': 'red', 'neela': 'blue', 'nila': 'blue', 'hara': 'green', 'peela': 'yellow', 'pila': 'yellow', 'safed': 'white', 'gulabi': 'pink', 'halka': 'light', 'gehra': 'dark',
  'badlo': 'swap', 'pura ghar': 'whole home', 'poora ghar': 'whole home', 'sab': 'all', 'lakdi': 'wood', 'palang': 'bed', 'almari': 'wardrobe', 'almirah': 'wardrobe', 'kursi': 'chair', 'paudha': 'plant',
};

const _rooms = <String, RoomType>{
  'living': RoomType.living, 'lounge': RoomType.lounge, 'kitchen': RoomType.kitchen, 'bedroom': RoomType.bedroom, 'bathroom': RoomType.bath, 'bath': RoomType.bath, 'toilet': RoomType.bath,
  'passage': RoomType.passage, 'lobby': RoomType.passage, 'stairs': RoomType.stair, 'staircase': RoomType.stair, 'parking': RoomType.parking, 'garage': RoomType.parking, 'balcony': RoomType.balcony, 'terrace': RoomType.balcony,
  'pooja': RoomType.pooja, 'study': RoomType.study, 'office': RoomType.study, 'dressing': RoomType.dressing, 'store': RoomType.store, 'storeroom': RoomType.store,
  'dining': RoomType.dining, 'utility': RoomType.utility, 'sitout': RoomType.sitout, 'verandah': RoomType.sitout, 'veranda': RoomType.sitout,
};

const _colours = <String, (String plain, String light, String dark)>{
  'white': ('#f7f6f2', '#fbfaf7', '#ece9e2'), 'cream': ('#f3e8cf', '#f8f0de', '#e6d3ab'), 'ivory': ('#f4ecd9', '#f8f3e6', '#e8dabc'), 'beige': ('#e0cfb2', '#ecdfc9', '#c7b08a'),
  'blue': ('#9dbfd8', '#cfe2ee', '#34536f'), 'green': ('#a9c0a0', '#cfdcc8', '#3f5f4c'), 'yellow': ('#f0d67f', '#f7e9b7', '#d9a92f'), 'orange': ('#e8b184', '#f4d6ba', '#c9713a'),
  'red': ('#b5544c', '#e3b3ac', '#7a2e33'), 'maroon': ('#7a2e33', '#a86a6c', '#5a1f25'), 'pink': ('#e7bcc0', '#f3dcdd', '#c07f88'), 'purple': ('#b9a6cb', '#dcd2e6', '#5f4a78'), 'lavender': ('#cfc3e0', '#e4ddee', '#8d7bab'),
  'grey': ('#c4c4c1', '#dedddb', '#5f6367'), 'gray': ('#c4c4c1', '#dedddb', '#5f6367'), 'brown': ('#a98463', '#d1b89c', '#64452f'), 'black': ('#3a3b3d', '#6b6d70', '#222325'), 'peach': ('#f2cdb0', '#f8e2d1', '#dba27a'),
};

const _floors = <String, Surface>{
  'wood': Surface(tex: 'laminate', color: '#ffffff'), 'laminate': Surface(tex: 'laminate', color: '#ffffff'), 'parquet': Surface(tex: 'parquet', color: '#d8a87c'),
  'marble': Surface(tex: 'marble', color: '#ffffff', size: 4), 'granite': Surface(tex: 'granite', color: '#8f9d8b', size: 2), 'kota': Surface(tex: 'granite', color: '#8f9d8b', size: 2),
  'vitrified': Surface(tex: 'marble', color: '#f1dfbd', size: 2),
};

const _things = <String, String>{
  'swing': 'swing', 'jhoola': 'swing', 'jhula': 'swing', 'tv': 'tv', 'television': 'tv', 'bed': 'bed', 'sofa': 'sofa', 'ac': 'ac', 'fridge': 'fridge', 'refrigerator': 'fridge', 'mandir': 'mandir', 'temple': 'mandir',
  'plant': 'plant', 'table': 'dining', 'coffee table': 'coffee', 'carpet': 'rug', 'rug': 'rug', 'wardrobe': 'wardrobe', 'cupboard': 'wardrobe', 'desk': 'desk', 'painting': 'art', 'picture': 'art', 'photo frame': 'art', 'lamp': 'floorlamp',
  'mirror': 'mirror', 'clock': 'clock', 'washing machine': 'washer', 'bathtub': 'bathtub', 'geyser': 'geyser', 'bookshelf': 'bookshelf', 'books': 'bookshelf', 'chair': 'chair', 'treadmill': 'treadmill', 'cot': 'cot', 'diwan': 'diwan',
};

Followed follow(HomePlan plan, int level, String request) {
  var now = plan, at = level;
  final answers = <String>[];
  // Several wishes can come in one go.
  final wishes = request.split(RegExp(r'[,;.\n]|\bthen\b|\band (?=make|add|paint|remove|swap|put|delete|change)|\baur (?=[a-z]+ (?:ko|me|mein|ka|ki)\b)', caseSensitive: false));
  for (final wish in wishes) {
    if (wish.trim().isEmpty) continue;
    final r = _one(now, at, wish);
    answers.add(r.answer);
    if (r.plan == null) return (plan: identical(now, plan) ? null : now, level: at, answer: answers.join(' '));
    now = r.plan!;
    at = r.level;
  }
  return answers.isEmpty ? (plan: null, level: level, answer: 'Type what you want to change.') : (plan: now, level: at, answer: answers.join(' '));
}

Followed _one(HomePlan plan, int level, String wish) {
  var t = ' ${wish.toLowerCase().replaceAll(RegExp(r"[^a-z0-9.'\- ]"), ' ').replaceAll('sit-out', 'sitout').replaceAll('sit out', 'sitout').replaceAll(RegExp(r'\s+'), ' ').trim()} ';
  for (final MapEntry(key: from, value: to) in _hindi.entries) {
    t = t.replaceAll(' $from ', ' $to ');
  }
  bool has(String words) => RegExp('\\b(?:$words)\\b').hasMatch(t);
  Followed no(String why) => (plan: null, level: level, answer: why);
  Followed yes(HomePlan? p, String done, String why, [int? at]) => p == null ? no(why) : (plan: p, level: at ?? level, answer: done);

  final adding = has('add|put|place|new|want|need|give|create|insert|build'), removing = has('remove|delete|take out|take away|without|no more|clear');
  final all = has('all|every|whole|entire|bedrooms|bathrooms|everywhere|home|house');

  // ---- The house as a whole ----
  if (has('storey|storeys|floors?') && !has('floor (?:of|in)|flooring|tiles?|${_floors.keys.join('|')}') && (adding || removing) && _find(plan, level, t).isEmpty) {
    if (removing) return yes(removeTopFloor(plan), 'Removed the top floor.', 'There is only one floor.', 0);
    if (plan.brief.isFlat || plan.floors.length >= 3) return no(plan.brief.isFlat ? 'A flat has one floor.' : 'Three floors is the most.');
    return yes(addFloor(plan, copy: true), 'Added a floor with the same rooms.', 'There is no space for stairs.', plan.floors.length);
  }
  if (has('move|shift')) {
    return no('To move a room, open Edit, choose Rooms and drag it. You can also type "swap" and two rooms.');
  }
  if (has('front|elevation|outside|exterior|facade')) {
    if (plan.brief.isFlat) return no('A flat has no front of its own.');
    const kinds = {'frame': 'frame|grand', 'fins': 'fins?|wood|slats?', 'jaali': 'jaali|jali|screen', 'tower': 'tower|stone', 'arches': 'haveli|arch|arches|rajasthani|traditional', 'columns': 'columns?|pillars?|tall|kothi|colonial', 'bands': 'bands?|stripes?|light bands'};
    final simple = has('simple|plain');
    final kind = kinds.entries.where((e) => has(e.value)).firstOrNull?.key;
    if (kind != null || simple) return yes(plan.withBrief(plan.brief.elevated(kind)), 'The front is now "${elevations[kind] ?? 'Simple'}". Choose Outside in 3D to see it.', '');
    final c = _colour(t);
    if (c != null) return yes(plan.withBrief(plan.brief.fronted(c.$2, plan.brief.frontTrim)), 'Painted the outside ${c.$1}.', '');
    for (final (name, wall, trim) in fronts) {
      if (t.contains(name.toLowerCase())) return yes(plan.withBrief(plan.brief.fronted(wall, trim)), 'The outside is now "$name".', '');
    }
    return no('Say which front: ${elevations.values.join(', ')}.');
  }

  final found = _find(plan, level, t);
  final kind = _type(t);

  // ---- Two rooms ----
  if (has('swap|exchange|interchange')) {
    if (found.length < 2) return no('Name the two rooms to swap.');
    final (l, a) = found[0];
    final (m, b) = found[1];
    if (l != m) return no('Both rooms must be on the same floor.');
    return yes(swapRooms(plan, l, a.id, b.id), 'Swapped ${a.name} and ${b.name}.', 'These two rooms cannot be swapped here.', l);
  }
  if (has('open') && kind == RoomType.kitchen && found.isNotEmpty) {
    final (l, k) = found.first;
    for (final w in plan.floors[l].walls) {
      if (w.a != k.id && w.b != k.id) continue;
      final o = plan.floors[l].room((w.a == k.id ? w.b : w.a) ?? '');
      if (o != null && const {RoomType.dining, RoomType.living, RoomType.lounge}.contains(o.type)) return yes(setWall(plan, l, w.a, w.b, false), 'Opened the kitchen to ${o.name}.', '', l);
    }
    return no('The kitchen has no wall towards the dining or living room.');
  }

  if (has('walls?') && has('between') && found.length > 1) {
    final (l, a) = found[0];
    final (m, b) = found[1];
    for (final w in plan.floors[l].walls) {
      if (l != m || !{w.a, w.b}.containsAll({a.id, b.id})) continue;
      return yes(setWall(plan, l, a.id, b.id, !removing), removing ? 'Opened ${a.name} and ${b.name} to each other.' : 'Put a wall between ${a.name} and ${b.name}.', '', l);
    }
    return no('${a.name} and ${b.name} do not share a wall.');
  }
  if (kind != null && found.isEmpty && !adding) return no('There is no ${kind.label.toLowerCase()} in this home.');

  // ---- Ceiling, floor and paint ----
  HomePlan each(HomePlan Function(HomePlan p, int l, String id) change) {
    final rooms = all && found.isEmpty
        ? [for (final f in plan.floors) for (final r in f.rooms) if (!r.type.openAir && r.type != RoomType.stair && r.type != RoomType.bath) (f.level, r)]
        : all && kind != null
            ? [for (final f in plan.floors) for (final r in f.rooms) if (r.type == kind) (f.level, r)]
            : [(found.first.$1, found.first.$2)];
    return rooms.fold(plan, (p, e) => change(p, e.$1, e.$2.id));
  }

  final where = all && found.isEmpty ? 'the home' : all && kind != null ? 'every ${kind.label.toLowerCase()}' : found.isEmpty ? '' : found.first.$2.name;
  final to = found.isEmpty ? level : found.first.$1;
  if (has('fans?')) return no('Every room already has a ceiling fan in 3D.');
  if (has('ceiling|pop')) {
    if (found.isEmpty && !all) return no('Say which room gets the ceiling.');
    const kinds = {'stars': 'stars?|starry|sky', 'wood': 'wood|wooden|strips?', 'beams': 'beams?', 'round': 'round|circle|circular|gol', 'layers': 'layers?|layered|double|two', 'plain': 'plain|simple|spotlights?'};
    final c = kinds.entries.where((e) => has(e.value)).firstOrNull?.key;
    if (c == null) return no('Say which ceiling: starry, wood, beams, round, layers or plain.');
    return yes(each((p, l, id) => ceilRoom(p, l, id, c)), 'New ceiling in $where. Walk inside in 3D and look up.', '', to);
  }
  if (removing && has('paint|colou?r|floor|flooring|tiles?')) {
    if (found.isEmpty && !all) return no('Say in which room.');
    final walls = has('paint|colou?r');
    return yes(each((p, l, id) => coverRoom(p, l, id, walls: walls)), 'The ${walls ? 'walls' : 'floor'} of $where match the style again.', '', to);
  }
  if (has('floor|flooring|tiles?|marble|granite|kota|parquet')) {
    final f = _floors.entries.where((e) => has('${e.key}(?:en)?')).firstOrNull;
    final c = _colour(t);
    if (f == null && c == null) return no('Say which floor: wood, parquet, marble, vitrified or granite.');
    if (found.isEmpty && !all) return no('Say which room gets the new floor.');
    final s = f?.value ?? Surface(tex: 'marble', color: c!.$2);
    return yes(each((p, l, id) => coverRoom(p, l, id, walls: false, surface: c == null ? s : Surface(tex: s.tex, color: c.$2, size: s.size))), 'New floor in $where.', '', to);
  }
  final colour = _colour(t);
  if (colour != null && !(adding && _thing(t) != null)) {
    if (found.isEmpty && !all) return no('Say which room to paint ${colour.$1}.');
    return yes(each((p, l, id) => coverRoom(p, l, id, walls: true, surface: Surface(color: colour.$2))), 'Painted $where ${colour.$1}.', '', to);
  }
  for (final look in looks) {
    if (!t.contains(look.name.toLowerCase())) continue;
    if (found.isEmpty && !all) return no('Say which room gets the "${look.name}" design.');
    return yes(each((p, l, id) => dress(p, l, id, look)), 'Dressed $where in "${look.name}".', '', to);
  }

  // ---- Doors and windows ----
  if (has('windows?|doors?') && removing) {
    if (found.isEmpty || has('doors?')) return no('Open Edit, choose Walls, touch the ${has('doors?') ? 'door' : 'window'} and then Remove.');
    final (l, r) = found.first;
    for (final w in plan.floors[l].walls) {
      if (w.a != r.id && w.b != r.id) continue;
      for (final o in w.openings) {
        if (o.kind == OpeningKind.window) return yes(changeOpening(plan, l, w, o, null), 'Removed a window from ${r.name}.', 'This window has to stay.', l);
      }
    }
    return no('${r.name} has no window.');
  }
  if (has('windows?|doors?') && (adding || has('bigger|wider|larger'))) {
    if (found.isEmpty) return no('Say in which room.');
    final (l, r) = found.first;
    final window = has('windows?'), f = plan.floors[l];
    final walls = [for (final w in f.walls) if ((w.a == r.id || w.b == r.id) && w.kind != WallKind.rail && (window ? w.kind == WallKind.external : w.kind == WallKind.internal)) w]..sort((a, b) => b.length.compareTo(a.length));
    if (!adding) {
      for (final w in walls) {
        for (final o in w.openings) {
          if ((o.kind == OpeningKind.window) != window) continue;
          for (final by in [2.0, 1.5, 1.0, .5]) {
            final next = changeOpening(plan, l, w, o, o.at(o.from - by / 2, o.to + by / 2));
            if (next != null) return yes(next, 'Made the ${window ? 'window' : 'door'} of ${r.name} wider.', '', l);
          }
        }
      }
      return no('There is no space for a wider ${window ? 'window' : 'door'} in ${r.name}.');
    }
    for (final w in walls) {
      final done = addOpening(plan, l, w, window ? OpeningKind.window : OpeningKind.door, w.length / 2);
      if (done != null) return yes(done.$1, 'Added a ${window ? 'window' : 'door'} to ${r.name}.', '', l);
    }
    return no('${r.name} has no free ${window ? 'outer' : 'inner'} wall for this.');
  }

  // ---- Furniture ----
  final thing = _thing(t);
  if (thing != null && (adding || removing)) {
    if (removing) {
      for (final (l, r) in found.isEmpty ? [for (final f in plan.floors) for (final r in f.rooms) (f.level, r)] : found) {
        for (final i in plan.floors[l].furniture) {
          if (i.type == thing.$2 && r.holds(i.x, i.y)) return yes(removeFurniture(plan, l, i), 'Removed the ${thing.$1.split(',').first.toLowerCase()} from ${r.name}.', '', l);
        }
      }
      return no('There is no ${thing.$1.split(',').first.toLowerCase()} ${found.isEmpty ? 'in the home' : 'in ${found.first.$2.name}'}.');
    }
    final into = found.firstOrNull ?? (plan.floors[level].heart == null ? null : (level, plan.floors[level].heart!));
    if (into == null) return no('Say in which room.');
    final done = addFurniture(plan, into.$1, into.$2, thing.$2, thing.$3, thing.$4);
    return yes(done?.$1, 'Added: ${thing.$1}, in ${into.$2.name}.', 'There is no free space for this in ${into.$2.name}.', into.$1);
  }

  // ---- Rooms ----
  final size = RegExp(r"(\d+(?:\.\d+)?) ?(?:ft|feet|foot|')? ?(?:x|by|into|\*) ?(\d+(?:\.\d+)?)").firstMatch(t);
  if (size != null && found.isNotEmpty) {
    final (l, r) = found.first;
    final w = double.parse(size[1]!) + .5, d = double.parse(size[2]!) + .5;
    for (final (a, b) in [(w, d), (d, w)]) {
      for (final (x, y) in [(r.x, r.y), (r.right - a, r.y), (r.x, r.front - b), (r.right - a, r.front - b)]) {
        final next = _sound(resizeRoom(plan, l, r.id, x, y, a, b), l);
        if (next != null) return yes(next, '${r.name} is now ${size[1]} by ${size[2]} ft inside.', '', l);
      }
    }
    return no('${r.name} cannot be ${size[1]} by ${size[2]} ft here. Try a size closer to ${(r.w - .5).round()} by ${(r.d - .5).round()}.');
  }
  final grow = has('bigger|larger|big|wider|increase|expand|enlarge|longer');
  if (grow || has('smaller|small|reduce|shrink|decrease|narrower')) {
    if (found.isEmpty) return no('Say which room to make ${grow ? 'bigger' : 'smaller'}.');
    final (l, r) = found.first;
    final feet = double.tryParse(RegExp(r'by (\d+(?:\.\d+)?)').firstMatch(t)?[1] ?? '') ?? 1.5;
    HomePlan? best;
    var gain = 0.0;
    for (final g in grips(plan.floors[l])) {
      for (final by in [feet, -feet]) {
        final next = _sound(moveWall(plan, l, g, g.at + by), l), now = next?.floors[l].room(r.id);
        final change = now == null ? 0.0 : (now.area - r.area) * (grow ? 1 : -1);
        if (change > gain) (best, gain) = (next, change);
      }
    }
    if (grow) {
      for (final (dx, dy, dw, dd) in [(0.0, 0.0, feet, 0.0), (-feet, 0.0, feet, 0.0), (0.0, 0.0, 0.0, feet), (0.0, -feet, 0.0, feet)]) {
        best ??= _sound(resizeRoom(plan, l, r.id, r.x + dx, r.y + dy, r.w + dw, r.d + dd), l);
      }
    }
    final now = best?.floors[l].room(r.id);
    String by(Room r) => '${_short(r.w - .5)} by ${_short(r.d - .5)} ft';
    return yes(best, now == null ? '' : '${r.name} went from ${by(r)} to ${by(now)}.', grow ? 'The rooms beside ${r.name} cannot give up more space.' : '${r.name} cannot be smaller.', l);
  }
  if (removing && found.isNotEmpty) {
    final (l, r) = found.first;
    // "Remove the shelf from the kitchen" must not cost a kitchen.
    var rest = t.replaceAll(' ${r.name.toLowerCase()} ', ' ');
    rest = rest.replaceAll(RegExp('\\b(?:${_rooms.keys.join('|')})s?\\b|\\b(?:remove|delete|take|out|away|clear|the|a|an|this|that|my|our|please|room|rooms|ko|do|dijiye|kar|karo|se|wala|wali|completely|one|floor|ground|first|\\d+)\\b'), ' ').trim();
    if (rest.isNotEmpty || found.length > 1) return no('To remove a whole room, type "Remove the ${r.name.toLowerCase()}". One change at a time, please.');
    if (plan.floors[l].rooms.length < 2) return no('This is the only room.');
    return yes(removeRoom(plan, l, r.id), 'Removed ${r.name}.', '', l);
  }
  if (has('rearrange|arrange|another arrangement|shuffle') && found.isNotEmpty) {
    final (l, r) = found.first;
    return yes(rearrange(plan, l, r.id), 'Arranged ${r.name} in another way.', 'There is no other good arrangement for ${r.name}.', l);
  }
  if (adding && kind != null) {
    for (final l in {level, for (final f in plan.floors) f.level}) {
      final done = addRoom(plan, l, kind);
      if (done != null) return yes(done.$1, 'Added: ${done.$1.floors[l].room(done.$2)?.name ?? kind.label}.', '', l);
    }
    for (final l in {level, for (final f in plan.floors) f.level}) {
      final done = carveRoom(plan, l, kind);
      if (done != null) return yes(done.$1, 'Added: ${done.$1.floors[l].room(done.$2)?.name ?? kind.label}, with space from ${done.$3.name}.', '', l);
    }
    return no('There is no space for a ${kind.label.toLowerCase()}. Remove or shrink a room first.');
  }
  if (found.isNotEmpty) return no('What should change in ${found.first.$2.name}? For example: bigger, 12 by 10, paint blue, add a sofa.');
  return no('Sorry, I did not understand "${wish.trim()}". Try: ${wordExamples.first}.');
}

String _short(double v) => v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(1);

/// The plan, unless a room on the floor can no longer be reached.
HomePlan? _sound(HomePlan? next, int level) => next == null || !allReachable(next.floors[level]) ? null : next;

/// The rooms named in a request, in the order they are named.
List<(int, Room)> _find(HomePlan plan, int level, String t) {
  final hits = <(int at, int length, int level, Room)>[];
  final floors = [plan.floors[level], for (final f in plan.floors) if (f.level != level) f];
  for (final f in floors) {
    for (final r in f.rooms) {
      final i = t.indexOf(' ${r.name.toLowerCase()} ');
      if (i >= 0 && !hits.any((h) => h.$1 == i && h.$2 >= r.name.length)) hits.add((i, r.name.length, f.level, r));
    }
  }
  for (final m in RegExp('\\b(${_rooms.keys.join('|')})s?\\b').allMatches(t)) {
    // Part of a full name that was found already, or another word for the same room.
    if (hits.any((h) => m.start >= h.$1 && m.start <= h.$1 + h.$2 + 1)) continue;
    final type = _rooms[m[1]!]!;
    for (final f in floors) {
      final r = f.rooms.where((r) => r.type == type && !hits.any((h) => h.$4 == r)).firstOrNull;
      if (r == null) continue;
      hits.add((m.start, m[1]!.length, f.level, r));
      break;
    }
  }
  hits.sort((a, b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : b.$2.compareTo(a.$2));
  return [for (final h in hits) (h.$3, h.$4)];
}

RoomType? _type(String t) {
  final m = RegExp('\\b(${_rooms.keys.join('|')})s?\\b').firstMatch(t);
  return m == null ? null : _rooms[m[1]!];
}

(String, String)? _colour(String t) {
  for (final MapEntry(key: name, value: (plain, light, dark)) in _colours.entries) {
    final m = RegExp('\\b(?:(light|pale|soft|dark|deep) )?$name\\b').firstMatch(t);
    if (m == null) continue;
    return switch (m[1]) { null => (name, plain), 'dark' || 'deep' => ('dark $name', dark), _ => ('light $name', light) };
  }
  return null;
}

/// The piece of furniture a request names, the longest name first.
(String, String, double, double)? _thing(String t) {
  (String, String, double, double)? best;
  var length = 0;
  for (final c in catalogue) {
    final name = c.$1.toLowerCase().split(RegExp(r'[,(]')).first.trim();
    if (name.length > length && RegExp('\\b${RegExp.escape(name)}s?\\b').hasMatch(t)) (best, length) = (c, name.length);
  }
  for (final MapEntry(key: name, value: type) in _things.entries) {
    if (name.length > length && RegExp('\\b${RegExp.escape(name)}s?\\b').hasMatch(t)) (best, length) = (catalogue.firstWhere((c) => c.$2 == type), name.length);
  }
  return best;
}
