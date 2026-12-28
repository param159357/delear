/// Core data model. All lengths are feet. The plan is drawn with the road at
/// the bottom: x grows to the right, y grows towards the road (front).
library;

enum PropertyKind { house, flat }

enum Facing {
  north(0, 'North'),
  east(90, 'East'),
  south(180, 'South'),
  west(270, 'West');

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
  pooja, study, dressing, store;

  bool get habitable =>
      this == living || this == lounge || this == kitchen || this == bedroom || this == study;
  bool get openAir => this == parking || this == balcony;
}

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
  });

  final double width, depth;
  final PropertyKind kind;
  final int floors, bedrooms, bathrooms;
  final bool parking, pooja, vastu;
  final Facing facing;
  final HomeStyle style;

  /// Open space left between the plot boundary and the building.
  final double openFront, openBack, openSides;

  /// Sides (seen from the road) where a neighbour's building touches this one.
  final bool sharedLeft, sharedRight;
  bool get noWindowsLeft => sharedLeft && (isFlat || openSides == 0);
  bool get noWindowsRight => sharedRight && (isFlat || openSides == 0);

  bool get isFlat => kind == PropertyKind.flat;

  /// A message for the user when the request makes no sense, else null.
  String? validate() {
    if (!width.isFinite || !depth.isFinite || width < 12 || depth < 18) {
      return 'The property must be at least 12 ft wide and 18 ft deep.';
    }
    if (width > 200 || depth > 200) return 'Each side can be 200 ft at most.';
    if (floors < 1 || floors > 3) return 'Choose 1 to 3 floors.';
    if (bedrooms < 1 || bedrooms > 8) return 'Choose 1 to 8 bedrooms.';
    if (bedrooms < floors - 1) return 'Add a bedroom or remove a floor.';
    if (bathrooms < floors) return 'Plan at least one bathroom per floor.';
    if (bathrooms > bedrooms + floors) return 'That is more bathrooms than these bedrooms need.';
    if (openFront < 0 || openBack < 0 || openSides < 0) return 'Open space cannot be negative.';
    if (!isFlat && (width - 2 * openSides < 12 || depth - openFront - openBack < 18)) {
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
      );

  Map<String, dynamic> toJson() => {
        'width': width, 'depth': depth, 'kind': kind.name, 'floors': floors,
        'bedrooms': bedrooms, 'bathrooms': bathrooms, 'parking': parking,
        'pooja': pooja, 'vastu': vastu, 'facing': facing.name, 'style': style.name,
        'openFront': openFront, 'openBack': openBack, 'openSides': openSides,
        'sharedLeft': sharedLeft, 'sharedRight': sharedRight,
      };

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
      );
}

class Room {
  Room(this.id, this.type, this.x, this.y, this.w, this.d, {this.owner, this.name = ''});
  final String id;
  final RoomType type;
  String name;
  double x, y, w, d;

  /// For an attached bath or dressing: the id of its bedroom.
  final String? owner;

  double get area => w * d;
  double get cx => x + w / 2;
  double get cy => y + d / 2;
  double get right => x + w;
  double get front => y + d;

  factory Room.fromJson(Map<String, dynamic> j) => Room(
        j['id'] as String, RoomType.values.byName(j['type'] as String),
        (j['x'] as num).toDouble(), (j['y'] as num).toDouble(), (j['w'] as num).toDouble(), (j['d'] as num).toDouble(),
        owner: j['owner'] as String?, name: j['name'] as String,
      );

  Map<String, dynamic> toJson() =>
      {'id': id, 'type': type.name, 'name': name, 'x': x, 'y': y, 'w': w, 'd': d, 'owner': ?owner};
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

  Map<String, dynamic> toJson() => {
        'vertical': vertical, 'at': at, 'from': from, 'to': to, 'kind': kind.name,
        'a': a, 'b': b, 'openings': [for (final o in openings) o.toJson()],
      };
}

/// [x],[y] is the centre; [w] runs along the wall behind it and [d] out into
/// the room. [turn] is quarter turns: 0 faces the front (+y), 1 faces +x,
/// 2 faces the back, 3 faces -x.
class Furniture {
  const Furniture(this.type, this.x, this.y, this.w, this.d, this.turn);
  final String type;
  final double x, y, w, d;
  final int turn;
  double get spanX => turn.isEven ? w : d;
  double get spanY => turn.isEven ? d : w;

  Furniture moved(double x, double y, [int? turn]) => Furniture(type, x, y, w, d, turn ?? this.turn);

  factory Furniture.fromJson(Map<String, dynamic> j) => Furniture(j['type'] as String, (j['x'] as num).toDouble(),
      (j['y'] as num).toDouble(), (j['w'] as num).toDouble(), (j['d'] as num).toDouble(), j['turn'] as int);
  Map<String, dynamic> toJson() => {'type': type, 'x': x, 'y': y, 'w': w, 'd': d, 'turn': turn};
}

class FloorPlan {
  FloorPlan(this.level, this.rooms);
  final int level;
  final List<Room> rooms;
  final List<Wall> walls = [];
  final List<Furniture> furniture = [];

  Room? room(String? id) {
    for (final r in rooms) {
      if (r.id == id) return r;
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
        'level': level,
        'rooms': [for (final r in rooms) r.toJson()],
        'walls': [for (final w in walls) w.toJson()],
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

  double get builtArea => bw * bd * floors.length;

  Map<String, dynamic> toJson() => {
        'plot': {'w': brief.width, 'd': brief.depth},
        'building': {'x': bx, 'y': by, 'w': bw, 'd': bd},
        'kind': brief.kind.name,
        'style': brief.style.name,
        'facing': brief.facing.degrees,
        'carInYard': carInYard,
        'shared': [brief.noWindowsLeft, brief.noWindowsRight],
        'floors': [for (final f in floors) f.toJson()],
      };
}
