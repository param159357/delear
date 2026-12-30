/// Ready room designs: paint, floor and furniture colours that go together.
library;

import 'furnish.dart';
import 'models.dart';

class Look {
  const Look(this.name, this.about, {required this.wall, required this.floor, required this.fabric, required this.wood, required this.cabinet});
  final String name, about, wall, fabric, wood, cabinet;
  final Surface floor;
}

const looks = <Look>[
  Look('Warm ivory', 'Cream walls, marble, soft beige', wall: '#f4ecd9', floor: Surface(tex: 'marble', color: '#f1dfbd', size: 2), fabric: '#c9b28f', wood: '#c79a6b', cabinet: '#efe6d3'),
  Look('Royal Indian', 'Maroon and gold with dark wood', wall: '#efdcb8', floor: Surface(tex: 'parquet', color: '#d8a87c'), fabric: '#7a2e33', wood: '#7a4a2f', cabinet: '#7a4a2f'),
  Look('Fresh sage', 'Green walls, oak and white', wall: '#b9c7b0', floor: Surface(tex: 'laminate', color: '#ffffff'), fabric: '#5f7a5f', wood: '#d9b88c', cabinet: '#f2f0ea'),
  Look('Coastal blue', 'Powder blue with light wood', wall: '#c9dfec', floor: Surface(tex: 'laminate', color: '#fff3e0'), fabric: '#2a405f', wood: '#e0c49c', cabinet: '#f5f5f2'),
  Look('Hotel grey', 'Greige, walnut and charcoal', wall: '#c9c2b6', floor: Surface(tex: 'marble', color: '#d9d6d0', size: 4), fabric: '#4a4f55', wood: '#6b4a36', cabinet: '#4a4f55'),
  Look('Terracotta', 'Earthy walls and Kota stone', wall: '#d9a283', floor: Surface(tex: 'granite', color: '#8f9d8b', size: 2), fabric: '#e8d8bd', wood: '#9a6844', cabinet: '#c98a62'),
  Look('Emerald luxury', 'Deep green, brass tones, marble', wall: '#dcd6c8', floor: Surface(tex: 'marble', color: '#ffffff', size: 4), fabric: '#1f4d40', wood: '#5d4030', cabinet: '#27463d'),
  Look('Blush', 'Soft pink, white and pale oak', wall: '#ecd0cf', floor: Surface(tex: 'laminate', color: '#fff6ea'), fabric: '#c98a91', wood: '#e3c9a4', cabinet: '#faf6f1'),
  Look('Bright white', 'White, light tiles, grey fabric', wall: '#f7f6f2', floor: Surface(tex: 'marble', color: '#f0e9dc', size: 4), fabric: '#9aa0a3', wood: '#d8bd98', cabinet: '#f7f6f2'),
  Look('Kids and play', 'Sky and sunny yellow', wall: '#cfe6f2', floor: Surface(tex: 'laminate', color: '#ffe9c4'), fabric: '#e0a92f', wood: '#e8cda2', cabinet: '#f4c95d'),
];

const _soft = {'sofa', 'lsofa', 'recliner', 'armchair', 'diwan', 'swing', 'bed', 'beanbag', 'pouffe', 'stool', 'rug'};
const _wooden = {'coffee', 'tv', 'dining', 'roundtable', 'nightstand', 'desk', 'bookshelf', 'console', 'jaali', 'bunk', 'cot', 'bench', 'clock', 'wallshelf'};
const _boxes = {'wardrobe', 'cabinet', 'counter', 'crockery', 'dresser', 'drawers', 'shoerack', 'island', 'basin', 'sink'};

/// Dresses one room, or with [everywhere] the whole home, in a look. Nothing moves.
HomePlan dress(HomePlan plan, int level, String id, Look look, {bool everywhere = false}) => HomePlan(
    plan.brief,
    [
      for (final f in plan.floors)
        () {
          bool chosen(Room? r) => r != null && (everywhere ? !r.type.openAir && r.type != RoomType.bath && r.type != RoomType.stair : f.level == level && r.id == id);
          return FloorPlan(f.level, [for (final r in f.rooms) chosen(r) ? r.change(walls: Surface(color: look.wall), floor: look.floor) : r], rules: f.rules)
            ..walls.addAll(f.walls)
            ..furniture.addAll([
              for (final i in f.furniture)
                i.photo != null || !chosen(roomAt(f, i.x, i.y))
                    ? i
                    : _soft.contains(i.type)
                        ? i.painted(look.fabric)
                        : _wooden.contains(i.type)
                            ? i.painted(look.wood)
                            : _boxes.contains(i.type)
                                ? i.painted(look.cabinet)
                                : i,
            ]);
        }(),
    ],
    plan.score, plan.title,
    bx: plan.bx, by: plan.by, bw: plan.bw, bd: plan.bd, carInYard: plan.carInYard);

/// Colours for the outside of a house: walls and trim.
const fronts = <(String, String, String)>[
  ('Ivory and teak', '#f3ead6', '#b98457'), ('White and charcoal', '#f5f4f0', '#4a4f55'), ('Warm grey', '#cfc9bf', '#8a6a50'), ('Sandstone', '#dcc39a', '#a5714a'),
  ('Terracotta', '#d29a78', '#f0e2cb'), ('Sage green', '#b7c4ab', '#ece6d6'), ('Sky and white', '#c5d9e4', '#f4f2ec'), ('Lemon cream', '#f2e3b0', '#a9714b'),
  ('Peach', '#efc7a8', '#8c5a44'), ('Deep grey', '#7f868b', '#d9b98d'),
];
