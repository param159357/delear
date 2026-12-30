/// Core data model. All lengths are feet. The plan is drawn with the road at
/// the bottom: x grows to the right, y grows towards the road (front).
library;

import 'plot.dart';

enum PropertyKind { house, flat }

enum Facing {
  north(0, 'North'),
  northEast(45, 'North-east'),
  east(90, 'East'),
  southEast(135, 'South-east'),
  south(180, 'South'),
  southWest(225, 'South-west'),
  west(270, 'West'),
  northWest(315, 'North-west');

  const Facing(this.degrees, this.label);
  final int degrees;
  final String label;
}

enum HomeStyle {
  modern('Modern'),
  traditional('Indian classic'),
  minimal('Minimal'),
  luxury('Luxury');

  const HomeStyle(this.label);
  final String label;
}

enum RoomType {
  living, lounge, kitchen, bedroom, bath, passage, stair, parking, balcony,
  pooja, study, dressing, store, dining, utility, sitout;

  bool get habitable =>
      this == living || this == lounge || this == kitchen || this == bedroom || this == study;
  bool get openAir => this == parking || this == balcony || this == sitout;

  /// What a room of this kind is called when it has no name of its own.
  String get label => switch (this) {
        living => 'Living room', lounge => 'Family lounge', kitchen => 'Kitchen', bedroom => 'Bedroom', bath => 'Bathroom',
        passage => 'Passage', stair => 'Stairs', parking => 'Parking', balcony => 'Balcony', pooja => 'Pooja room',
        study => 'Study', dressing => 'Dressing', store => 'Store', dining => 'Dining', utility => 'Utility', sitout => 'Sit-out',
      };
}

/// Front elevations the 3D view can build.
const elevations = {
  'frame': 'Grand frame', 'fins': 'Wood fins', 'jaali': 'Jaali screen', 'tower': 'Stone tower',
  'arches': 'Haveli arches', 'columns': 'Tall columns', 'bands': 'Light bands',
};

/// Ceilings the 3D view can build. Without one, a room gets a border with hidden light.
const ceilings = {
  'plain': 'Plain with spotlights', 'layers': 'Two layers with hidden light', 'wood': 'Wood strips',
  'beams': 'Wood beams', 'round': 'Round with light ring', 'stars': 'Starry lights',
};

/// What the user asks for.
class Brief {
  const Brief({
    required this.width,
    required this.depth,
    this.kind = PropertyKind.house,
    this.floors = 1,
    this.bedrooms = 2,
    this.bathrooms = 2,
    this.parking = false,
    this.pooja = false,
    this.vastu = true,
    this.facing = Facing.east,
    this.style = HomeStyle.modern,
    this.openFront = 0,
    this.openBack = 0,
    this.openSides = 0,
    this.sharedLeft = false,
    this.sharedRight = false,
    this.frontWall,
    this.frontTrim,
    this.outline,
    this.elevation,
  });

  /// For a plot with an [outline], the size of the smallest rectangle around it.
  final double width, depth;

  /// The corners of a plot that is not a rectangle, else null.
  final List<Corner>? outline;
  final PropertyKind kind;
  final int floors, bedrooms, bathrooms;
  final bool parking, pooja, vastu;
  final Facing facing;
  final HomeStyle style;

  /// Open space left between the plot boundary and the building.
  final double openFront, openBack, openSides;

  /// Sides (seen from the road) where a neighbour's building touches this one.
  final bool sharedLeft, sharedRight;

  /// The owner's colours for the outside of the house, '#rrggbb'.
  final String? frontWall, frontTrim;

  /// The ready-made front elevation, from [elevations]. Null for a simple front.
  final String? elevation;
  bool get noWindowsLeft => sharedLeft && (isFlat || openSides == 0);
  bool get noWindowsRight => sharedRight && (isFlat || openSides == 0);

  bool get isFlat => kind == PropertyKind.flat;

  /// A message for the user when the request makes no sense, else null.
  String? validate() {
    if (!width.isFinite || !depth.isFinite || width < 12 || depth < 18) {
      return 'The property must be at least 12 ft wide and 18 ft deep.';
    }
    if (width > 200 || depth > 200) return 'Each side can be 200 ft at most.';
    if (outline case final o?) {
      if (o.length < 3 || tangled(o)) return 'The sides of this plot cross each other. Move the corners apart.';
      if (outlineArea(o) < 250) return 'The plot must be at least 250 sq ft.';
    }
    if (floors < 1 || floors > 3) return 'Choose 1 to 3 floors.';
    if (bedrooms < 1 || bedrooms > 8) return 'Choose 1 to 8 bedrooms.';
    if (bedrooms < floors - 1) return 'Add a bedroom or remove a floor.';
    if (bathrooms < floors) return 'Plan at least one bathroom per floor.';
    if (bathrooms > bedrooms + floors) return 'That is more bathrooms than these bedrooms need.';
    if (openFront < 0 || openBack < 0 || openSides < 0) return 'Open space cannot be negative.';
    if (outline == null && !isFlat && (width - 2 * openSides < 12 || depth - openFront - openBack < 18)) {
      return 'The open space leaves too little room for the building.';
    }
    return null;
  }

  Brief copyWith({int? floors, int? bedrooms, int? bathrooms, bool? parking, HomeStyle? style}) => Brief(
        width: width, depth: depth, kind: kind,
        floors: floors ?? this.floors,
        bedrooms: bedrooms ?? this.bedrooms,
        bathrooms: bathrooms ?? this.bathrooms,
        parking: parking ?? this.parking,
        pooja: pooja, vastu: vastu, facing: facing,
        style: style ?? this.style,
        openFront: openFront, openBack: openBack, openSides: openSides,
        sharedLeft: sharedLeft, sharedRight: sharedRight,
        frontWall: frontWall, frontTrim: frontTrim, outline: outline, elevation: elevation,
      );

  /// The same home with another front. Nulls bring back the style's own colours.
  Brief fronted(String? wall, String? trim) => Brief.fromJson({...toJson()..remove('frontWall')..remove('frontTrim'), 'frontWall': ?wall, 'frontTrim': ?trim});

  Map<String, dynamic> toJson() => {
        'width': width, 'depth': depth, 'kind': kind.name, 'floors': floors,
        'bedrooms': bedrooms, 'bathrooms': bathrooms, 'parking': parking,
        'pooja': pooja, 'vastu': vastu, 'facing': facing.name, 'style': style.name,
        'openFront': openFront, 'openBack': openBack, 'openSides': openSides,
        'sharedLeft': sharedLeft, 'sharedRight': sharedRight,
        'frontWall': ?frontWall, 'frontTrim': ?frontTrim,
        if (outline case final o?) 'outline': [for (final p in o) [p.$1, p.$2]],
        'elevation': ?elevation,
      };

  /// The same home with a ready-made front, or none.
  Brief elevated(String? id) => Brief.fromJson({...toJson()..remove('elevation'), if (elevations.containsKey(id)) 'elevation': id});

  factory Brief.fromJson(Map<String, dynamic> j) => Brief(
        width: (j['width'] as num).toDouble(),
        depth: (j['depth'] as num).toDouble(),
        kind: PropertyKind.values.byName(j['kind'] as String),
        floors: j['floors'] as int,
        bedrooms: j['bedrooms'] as int,
        bathrooms: j['bathrooms'] as int,
        parking: j['parking'] as bool,
        pooja: j['pooja'] as bool,
        vastu: j['vastu'] as bool,
        facing: Facing.values.byName(j['facing'] as String),
        style: HomeStyle.values.byName(j['style'] as String),
        openFront: (j['openFront'] as num).toDouble(),
        openBack: (j['openBack'] as num).toDouble(),
        openSides: (j['openSides'] as num).toDouble(),
        sharedLeft: j['sharedLeft'] as bool? ?? false,
        sharedRight: j['sharedRight'] as bool? ?? false,
        frontWall: j['frontWall'] as String?,
        frontTrim: j['frontTrim'] as String?,
        elevation: j['elevation'] as String?,
        outline: j['outline'] == null ? null : [for (final p in j['outline'] as List) (((p as List)[0] as num).toDouble(), (p[1] as num).toDouble())],
      );
}

/// A paint colour, a built-in material or a photo of the owner's own tile.
class Surface {
  const Surface({this.color, this.tex, this.photo, this.size = 2});

  /// '#rrggbb'. Tints [tex] when both are given.
  final String? color;
  final String? tex, photo;

  /// Side of one tile in feet, for photos and jointed tiles.
  final double size;

  factory Surface.fromJson(Map<String, dynamic> j) => Surface(
      color: j['color'] as String?, tex: j['tex'] as String?, photo: j['photo'] as String?, size: (j['size'] as num).toDouble());
  Map<String, dynamic> toJson() => {'color': ?color, 'tex': ?tex, 'photo': ?photo, 'size': size};
}

class Room {
  Room(this.id, this.type, this.x, this.y, this.w, this.d, {this.owner, this.name = '', this.walls, this.floor, this.side, this.ceiling});
  final String id;
  final RoomType type;
  String name;
  double x, y, w, d;

  /// For an attached bath or dressing: the id of its bedroom.
  final String? owner;

  /// What covers the walls and floor, when it differs from the style.
  final Surface? walls, floor;

  /// One of [ceilings], or null for the usual one.
  final String? ceiling;

  /// For stairs, the edge they are entered from: 0 front, 1 right, 2 back,
  /// 3 left. The same on every floor.
  int? side;

  double get area => w * d;
  double get cx => x + w / 2;
  double get cy => y + d / 2;
  double get right => x + w;
  double get front => y + d;

  bool holds(double px, double py) => px > x && px < right && py > y && py < front;
  bool overlaps(Room o) => o.x < right && o.right > x && o.y < front && o.front > y;

  Room at(double x, double y, [double? w, double? d]) =>
      Room(id, type, x, y, w ?? this.w, d ?? this.d, owner: owner, name: name, walls: walls, floor: floor, side: side, ceiling: ceiling);

  Room change({RoomType? type, String? name, Surface? walls, Surface? floor, bool plainWalls = false, bool plainFloor = false, bool free = false, String? ceiling, bool plainCeiling = false}) =>
      Room(id, type ?? this.type, x, y, w, d,
          owner: free ? null : owner, name: name ?? this.name,
          walls: plainWalls ? null : walls ?? this.walls, floor: plainFloor ? null : floor ?? this.floor, side: side, ceiling: plainCeiling ? null : ceiling ?? this.ceiling);

  factory Room.fromJson(Map<String, dynamic> j) {
    Surface? surface(String key) => j[key] == null ? null : Surface.fromJson(j[key] as Map<String, dynamic>);
    return Room(
      j['id'] as String, RoomType.values.byName(j['type'] as String),
      (j['x'] as num).toDouble(), (j['y'] as num).toDouble(), (j['w'] as num).toDouble(), (j['d'] as num).toDouble(),
      owner: j['owner'] as String?, name: j['name'] as String, walls: surface('walls'), floor: surface('floor'), side: j['side'] as int?, ceiling: j['ceiling'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id, 'type': type.name, 'name': name, 'x': x, 'y': y, 'w': w, 'd': d,
        'owner': ?owner, 'walls': ?walls?.toJson(), 'floor': ?floor?.toJson(), 'side': ?side, 'ceiling': ?ceiling,
      };
}

enum WallKind { external, internal, rail }

enum OpeningKind { door, entrance, slider, archway, window }

/// A gap in a wall, from [from] to [to] feet along it.
class Opening {
  const Opening(this.kind, this.from, this.to, this.sill, this.head);
  final OpeningKind kind;
  final double from, to, sill, head;
  double get width => to - from;
  bool get walkable => kind != OpeningKind.window;

  Opening at(double from, double to) => Opening(kind, from, to, sill, head);

  factory Opening.fromJson(Map<String, dynamic> j) => Opening(OpeningKind.values.byName(j['kind'] as String), (j['from'] as num).toDouble(),
      (j['to'] as num).toDouble(), (j['sill'] as num).toDouble(), (j['head'] as num).toDouble());
  Map<String, dynamic> toJson() =>
      {'kind': kind.name, 'from': from, 'to': to, 'sill': sill, 'head': head};
}

/// An axis-aligned wall. [a] is the room on the left/top, [b] on the right/bottom.
class Wall {
  Wall(this.vertical, this.at, this.from, this.to, this.kind, this.a, this.b);
  final bool vertical;
  final double at, from, to;
  final WallKind kind;
  final String? a, b;
  final List<Opening> openings = [];
  double get length => to - from;

  factory Wall.fromJson(Map<String, dynamic> j) => Wall(j['vertical'] as bool, (j['at'] as num).toDouble(), (j['from'] as num).toDouble(),
      (j['to'] as num).toDouble(), WallKind.values.byName(j['kind'] as String), j['a'] as String?, j['b'] as String?)
    ..openings.addAll([for (final o in j['openings'] as List) Opening.fromJson(o as Map<String, dynamic>)]);

  Map<String, dynamic> toJson() => {
        'vertical': vertical, 'at': at, 'from': from, 'to': to, 'kind': kind.name,
        'a': a, 'b': b, 'openings': [for (final o in openings) o.toJson()],
      };
}

/// [x],[y] is the centre; [w] runs along the wall behind it and [d] out into
/// the room. [turn] is quarter turns: 0 faces the front (+y), 1 faces +x,
/// 2 faces the back, 3 faces -x.
class Furniture {
  const Furniture(this.type, this.x, this.y, this.w, this.d, this.turn, {this.color, this.photo, this.h});

  /// A type the 3D view can build, or 'photo' for the owner's own piece.
  final String type;
  final double x, y, w, d;
  final int turn;

  /// A colour for the main material, and for photo pieces the picture and height.
  final String? color, photo;
  final double? h;

  /// Things on a wall, such as pictures and air conditioners.
  static const onWalls = {'art', 'ac', 'mirror', 'clock', 'wallshelf', 'geyser', 'purifier'};
  bool get hangs => onWalls.contains(type);

  /// Whether other furniture can stand in the same place.
  bool get clear => hangs || type == 'rug';
  double get spanX => turn.isEven ? w : d;
  double get spanY => turn.isEven ? d : w;

  Furniture moved(double x, double y, [int? turn]) => Furniture(type, x, y, w, d, turn ?? this.turn, color: color, photo: photo, h: h);
  Furniture sized(double w, double d) => Furniture(type, x, y, w, d, turn, color: color, photo: photo, h: h == null ? null : h! * w / this.w);
  Furniture painted(String? color) => Furniture(type, x, y, w, d, turn, color: color, photo: photo, h: h);

  factory Furniture.fromJson(Map<String, dynamic> j) => Furniture(j['type'] as String, (j['x'] as num).toDouble(),
      (j['y'] as num).toDouble(), (j['w'] as num).toDouble(), (j['d'] as num).toDouble(), j['turn'] as int,
      color: j['color'] as String?, photo: j['photo'] as String?, h: (j['h'] as num?)?.toDouble());
  Map<String, dynamic> toJson() => {'type': type, 'x': x, 'y': y, 'w': w, 'd': d, 'turn': turn, 'color': ?color, 'photo': ?photo, 'h': ?h};
}

class FloorPlan {
  FloorPlan(this.level, this.rooms, {this.rules = const {}});
  final int level;
  final List<Room> rooms;
  final List<Wall> walls = [];
  final List<Furniture> furniture = [];

  /// Walls put up (true) or taken out (false) by hand, by [pairKey].
  final Map<String, bool> rules;

  static String pairKey(String? a, String? b) => (([a ?? '', b ?? '']..sort()).join('|'));

  Room? ofType(RoomType t) => rooms.where((r) => r.type == t).firstOrNull;

  /// The room guests are received in, or whatever comes closest.
  Room? get heart => ofType(RoomType.living) ?? ofType(RoomType.lounge) ?? ofType(RoomType.dining) ?? ofType(RoomType.passage);

  /// Which edge of the stairs is open, see [Room.side].
  int stairSide(Room stair) {
    if (stair.side case final s?) return s;
    (int, double)? best;
    for (final o in rooms) {
      if (o == stair || o.type.openAir) continue;
      final across = (o.front < stair.front ? o.front : stair.front) - (o.y > stair.y ? o.y : stair.y);
      final along = (o.right < stair.right ? o.right : stair.right) - (o.x > stair.x ? o.x : stair.x);
      final side = across > 0 && o.x == stair.right ? 1 : across > 0 && o.right == stair.x ? 3 : along > 0 && o.y == stair.front ? 0 : along > 0 && o.front == stair.y ? 2 : -1;
      if (side < 0) continue;
      final wish = switch (o.type) { RoomType.passage => 90, RoomType.lounge => 60, RoomType.dining => 50, RoomType.living => 45, _ => 0 };
      // The flights need about ten feet to run.
      final cost = wish + (side.isOdd ? across : along) + ((side.isOdd ? stair.w : stair.d) >= 9 ? 40 : 0);
      if (best == null || cost > best.$2) best = (side, cost);
    }
    return best?.$1 ?? 0;
  }

  Room? room(String? id) {
    for (final r in rooms) {
      if (r.id == id) return r;
    }
    return null;
  }

  /// Reads a floor back exactly as it was, walls and doors included.
  factory FloorPlan.fromJson(Map<String, dynamic> j) {
    final f = FloorPlan(j['level'] as int, [for (final r in j['rooms'] as List) Room.fromJson(r as Map<String, dynamic>)],
        rules: {...?(j['rules'] as Map<String, dynamic>?)?.cast<String, bool>()});
    f.walls.addAll([for (final w in j['walls'] as List) Wall.fromJson(w as Map<String, dynamic>)]);
    f.furniture.addAll([for (final i in j['furniture'] as List) Furniture.fromJson(i as Map<String, dynamic>)]);
    return f;
  }

  Map<String, dynamic> toJson() => {
        'level': level,
        'rooms': [for (final r in rooms) r.type == RoomType.stair ? {...r.toJson(), 'side': stairSide(r)} : r.toJson()],
        'walls': [for (final w in walls) w.toJson()],
        if (rules.isNotEmpty) 'rules': rules,
        'furniture': [for (final f in furniture) f.toJson()],
      };
}

/// Each part is 0..100.
class Score {
  const Score({required this.space, required this.light, required this.flow, required this.vastu, required this.total});
  final int space, light, flow, vastu, total;

  factory Score.fromJson(Map<String, dynamic> j) => Score(
      space: j['space'] as int, light: j['light'] as int, flow: j['flow'] as int, vastu: j['vastu'] as int, total: j['total'] as int);
  Map<String, dynamic> toJson() => {'space': space, 'light': light, 'flow': flow, 'vastu': vastu, 'total': total};
}

class HomePlan {
  HomePlan(this.brief, this.floors, this.score, this.title,
      {required this.bx, required this.by, required this.bw, required this.bd, required this.carInYard});
  final Brief brief;
  final List<FloorPlan> floors;
  final Score score;
  final String title;

  /// The building footprint within the plot.
  final double bx, by, bw, bd;
  final bool carInYard;

  /// The same home with one floor replaced.
  HomePlan withFloor(FloorPlan floor, {Score? score}) => HomePlan(
      brief, [for (final f in floors) f.level == floor.level ? floor : f], score ?? this.score, title,
      bx: bx, by: by, bw: bw, bd: bd, carInYard: carInYard);

  HomePlan withBrief(Brief b) => HomePlan(b, floors, score, title, bx: bx, by: by, bw: bw, bd: bd, carInYard: carInYard);

  double get builtArea => floors.fold(0, (s, f) => s + f.rooms.fold(0, (t, r) => t + r.area));

  Map<String, dynamic> toJson() => {
        'plot': {
          'w': brief.width, 'd': brief.depth,
          if (brief.outline case final o?) 'outline': [for (final p in o) [p.$1, p.$2]],
          if (carInYard && brief.outline != null)
            if (carSpot(brief, floors.first.rooms) case final c?) 'car': [c.$1, c.$2],
        },
        'building': {'x': bx, 'y': by, 'w': bw, 'd': bd},
        'kind': brief.kind.name,
        'style': brief.style.name,
        'front': {'wall': ?brief.frontWall, 'trim': ?brief.frontTrim},
        if (!brief.isFlat) 'elevation': ?brief.elevation,
        'facing': brief.facing.degrees,
        'carInYard': carInYard,
        'shared': [brief.outline == null && brief.noWindowsLeft, brief.outline == null && brief.noWindowsRight],
        'floors': [for (final f in floors) f.toJson()],
      };
}
