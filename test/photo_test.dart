import 'package:delear/core/generator.dart';
import 'package:delear/core/models.dart';
import 'package:delear/data/cutout.dart';
import 'package:delear/ui/editor.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

void main() {
  // A red cupboard before a slightly uneven wall.
  final photo = img.Image(width: 800, height: 600);
  for (final p in photo) {
    final v = 215 + (p.x + p.y) ~/ 80;
    final inside = p.x > 250 && p.x < 550 && p.y > 100 && p.y < 500;
    inside ? p.setRgb(170, 40, 30) : p.setRgb(v, v, v - 6);
  }
  final jpg = img.encodeJpg(photo, quality: 92);

  test('furniture is cut out of a plain background', () {
    final c = plainBackground(jpg)!;
    expect(c.ratio, closeTo(400 / 300, .05));
    final cut = img.decodePng(c.png)!;
    expect(cut.getPixel(cut.width ~/ 2, cut.height ~/ 2).a, 255);
    expect(int.parse(c.color.substring(1, 3), radix: 16), closeTo(170, 12));
    expect(plainBackground(img.encodeJpg(img.Image(width: 300, height: 300))), isNull, reason: 'an empty picture has no furniture');
  });

  test('tiles and colours come from the right spot', () {
    final tile = img.decodeJpg(cropTile((jpg, .4, .3, .2))!)!;
    expect((tile.width, tile.height), (512, 512));
    expect(tile.getPixel(256, 256).r, closeTo(170, 8));
    final c = colourAt((jpg, .05, .9))!;
    expect(int.parse(c.substring(1, 3), radix: 16), greaterThan(205));
  });

  test('touches in 3D find what was touched', () {
    final plan = generateLayouts(const Brief(width: 30, depth: 40, floors: 2, bedrooms: 3, bathrooms: 3)).plans.first;
    final e = Editor(plan), f = plan.floors.first;
    for (final w in f.walls.where((w) => w.kind != WallKind.rail)) {
      final n = w.vertical ? [1.0, 0.0, 0.0] : [0.0, 0.0, 1.0];
      (double, double) at(double s) => w.vertical ? (w.at + .2, w.from + s) : (w.from + s, w.at + .2);
      for (final o in w.openings) {
        final (x, y) = at((o.from + o.to) / 2);
        final p = e.touched(0, null, x, y, (o.sill + o.head) / 2, n, '');
        expect(p, isA<OpeningPick>().having((p) => p.opening, 'opening', o));
      }
    }
    final r = f.ofType(RoomType.living)!;
    expect(e.touched(0, null, r.cx, r.cy, 0, [0, 1, 0], 'floor'), isA<RoomPick>().having((p) => p.id, 'room', r.id));
    expect(e.touched(1, 0, 0, 0, 0, [0, 1, 0], ''), isA<ItemPick>());
    expect(e.level, 1);
  });
}
