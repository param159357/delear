import 'package:flutter/material.dart';

import '../core/models.dart';
import '../data/app.dart';
import '../data/own_items.dart';
import 'capture_page.dart';
import 'theme.dart';

Color parseColor(String hex) => Color(0xFF000000 | int.parse(hex.substring(1), radix: 16));
String hexOf(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

/// Wall paints people commonly choose, with plain names.
const paints = <(String, String)>[
  ('White', '#f7f6f2'), ('Ivory', '#f4ecd9'), ('Cream', '#f1e2c0'), ('Beige', '#dfcfb4'), ('Sand', '#cdb690'), ('Greige', '#c9c2b6'),
  ('Light grey', '#d4d6d5'), ('Slate grey', '#8b9399'), ('Charcoal', '#4a4f55'), ('Peach', '#f3cdb2'), ('Coral', '#e59a80'), ('Terracotta', '#c1694a'),
  ('Lemon', '#f5e79c'), ('Mustard', '#d9a53a'), ('Mint', '#cfe5d3'), ('Sage', '#a3b59a'), ('Olive', '#7c8354'), ('Forest', '#365a46'),
  ('Sky', '#c9dfec'), ('Powder blue', '#9dbdd3'), ('Teal', '#2f7f86'), ('Navy', '#2a405f'), ('Blush', '#ecd0cf'), ('Rose', '#c98a91'),
  ('Lilac', '#d9d0e6'), ('Plum', '#6d4866'), ('Coffee', '#7a5a43'), ('Maroon', '#7a2e33'),
];

/// Coverings the 3D view can show, with a colour to stand for each here.
const _coverings = <(String, String, String?, double, String)>[
  // name, texture, tint, tile side in feet, swatch
  ('White marble', 'marble', '#ffffff', 2, '#eceae6'), ('Cream marble', 'marble', '#f1dfbd', 2, '#e9d8b8'), ('Grey marble', 'marble', '#a9abad', 2, '#a9abad'),
  ('Black marble', 'marble', '#3b3b3d', 2, '#3b3b3d'), ('Large vitrified tile', 'marble', '#f0e9dc', 4, '#e9e2d4'), ('Light granite', 'granite', '#ffffff', 2, '#b9b6b1'),
  ('Dark granite', 'granite', '#6b6b6b', 2, '#5c5b5a'), ('Red granite', 'granite', '#c07a63', 2, '#a5705f'), ('Small square tiles', 'tiles', '#ffffff', 1, '#f0f0ee'),
  ('Blue tiles', 'tiles', '#7fa9c4', 1, '#7fa9c4'), ('Green tiles', 'tiles', '#8fb59b', 1, '#8fb59b'), ('Oak wood', 'laminate', '#ffffff', 2, '#c9a67d'),
  ('Dark wood', 'laminate', '#9a6f50', 2, '#7f5a41'), ('Herringbone wood', 'parquet', '#ffffff', 2, '#a97c56'), ('Walnut panels', 'walnut', '#ffffff', 2, '#6b4a36'),
  ('Slate', 'slate', '#ffffff', 2, '#6e7276'), ('Natural stone', 'stone', '#ffffff', 2, '#b7a88f'), ('Brick', 'brick', '#ffffff', 2, '#a5583f'),
  ('Kota stone', 'granite', '#8f9d8b', 2, '#8a9686'), ('Carpet', 'teddy', '#c9bfae', 2, '#c9bfae'),
];

/// The answer from a sheet; a null [surface] brings back the style's own.
class SurfaceChoice {
  const SurfaceChoice(this.surface, {this.everywhere = false});
  final Surface? surface;
  final bool everywhere;
}

/// Lets the owner choose paint, tiles, or something from a photo.
Future<SurfaceChoice?> chooseSurface(BuildContext context, App app, {required bool walls, required String room}) => showModalBottomSheet<SurfaceChoice>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _SurfaceSheet(app: app, walls: walls, room: room),
    );

class _SurfaceSheet extends StatefulWidget {
  const _SurfaceSheet({required this.app, required this.walls, required this.room});
  final App app;
  final bool walls;
  final String room;

  @override
  State<_SurfaceSheet> createState() => _SurfaceSheetState();
}

class _SurfaceSheetState extends State<_SurfaceSheet> {
  late bool _paint = widget.walls;
  bool _all = false;

  void _done(Surface? s) => Navigator.pop(context, SurfaceChoice(s, everywhere: _all));

  Future<void> _photo(OwnKind kind) async {
    final item = await Navigator.push(context, MaterialPageRoute<OwnItem>(builder: (_) => CapturePage(app: widget.app, kind: kind)));
    if (item != null && mounted) _done(_ofItem(item));
  }

  static Surface _ofItem(OwnItem i) => i.kind == OwnKind.colour ? Surface(color: i.color) : Surface(photo: i.id, size: i.w);

  @override
  Widget build(BuildContext context) {
    final own = widget.app.own.of(_paint ? OwnKind.colour : OwnKind.tile);
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .72,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 20), children: [
          Text(widget.walls ? 'Walls of ${widget.room}' : 'Floor of ${widget.room}', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          if (widget.walls)
            SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: const [ButtonSegment(value: true, label: Text('Paint')), ButtonSegment(value: false, label: Text('Tiles and panels'))],
              selected: {_paint},
              onSelectionChanged: (v) => setState(() => _paint = v.first),
            ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: const Text('Use in every room'),
            subtitle: const Text('Leaves bathrooms as they are'),
            value: _all,
            onChanged: (v) => setState(() => _all = v ?? false),
          ),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _photo(_paint ? OwnKind.colour : OwnKind.tile),
                icon: const Icon(Icons.photo_camera_outlined),
                label: Text(_paint ? 'Colour from photo' : 'Tile from photo'),
              ),
            ),
            const SizedBox(width: 10),
            OutlinedButton(onPressed: () => _done(null), child: const Text('Reset')),
          ]),
          const SizedBox(height: 14),
          if (own.isNotEmpty) ...[
            const Text('Mine', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            _Grid([
              for (final i in own)
                Swatch(name: i.name, color: i.color == null ? line : parseColor(i.color!), picture: i.kind == OwnKind.tile ? OwnPicture(widget.app, i.id) : null, onTap: () => _done(_ofItem(i))),
            ]),
            const SizedBox(height: 14),
          ],
          if (_paint) ...[
            _Grid([for (final (name, hex) in paints) Swatch(name: name, color: parseColor(hex), onTap: () => _done(Surface(color: hex)))]),
            const SizedBox(height: 14),
            AnyColour(onPick: (c) => _done(Surface(color: c))),
          ] else
            _Grid([
              for (final (name, tex, tint, size, swatch) in _coverings)
                Swatch(name: name, color: parseColor(swatch), tiled: true, onTap: () => _done(Surface(tex: tex, color: tint, size: size))),
            ]),
        ]),
      ),
    );
  }
}

/// Lets the owner choose a colour for a piece of furniture. An empty string resets it.
Future<String?> chooseColour(BuildContext context, App app) => showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(c).height * .66,
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 20), children: [
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () async {
                    final item = await Navigator.push(c, MaterialPageRoute<OwnItem>(builder: (_) => CapturePage(app: app, kind: OwnKind.colour)));
                    if (item != null && c.mounted) Navigator.pop(c, item.color);
                  },
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: const Text('Colour from photo'),
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton(onPressed: () => Navigator.pop(c, ''), child: const Text('Reset')),
            ]),
            const SizedBox(height: 14),
            _Grid([for (final (name, hex) in paints) Swatch(name: name, color: parseColor(hex), onTap: () => Navigator.pop(c, hex))]),
            const SizedBox(height: 14),
            AnyColour(onPick: (v) => Navigator.pop(c, v)),
          ]),
        ),
      ),
    );

class _Grid extends StatelessWidget {
  const _Grid(this.children);
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final n = (box.maxWidth / 86).floor().clamp(3, 8), w = (box.maxWidth - 10 * (n - 1)) / n;
        return Wrap(spacing: 10, runSpacing: 12, children: [for (final c in children) SizedBox(width: w, child: c)]);
      });
}

class Swatch extends StatelessWidget {
  const Swatch({super.key, required this.name, required this.color, required this.onTap, this.picture, this.tiled = false});
  final String name;
  final Color color;
  final Widget? picture;
  final bool tiled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Column(children: [
          Container(
            height: 56,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(10), border: Border.all(color: line)),
            child: picture ?? (tiled ? CustomPaint(size: Size.infinite, painter: _Joints(color)) : null),
          ),
          const SizedBox(height: 4),
          Text(name, maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, height: 1.15)),
        ]),
      );
}

class _Joints extends CustomPainter {
  _Joints(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..strokeWidth = 1
      ..color = (color.computeLuminance() > .4 ? Colors.black : Colors.white).withValues(alpha: .22);
    for (final x in const [1 / 3, 2 / 3]) {
      canvas.drawLine(Offset(size.width * x, 0), Offset(size.width * x, size.height), p);
    }
    canvas.drawLine(Offset(0, size.height / 2), Offset(size.width, size.height / 2), p);
  }

  @override
  bool shouldRepaint(_Joints old) => old.color != color;
}

/// A picture of one of the owner's items.
class OwnPicture extends StatelessWidget {
  const OwnPicture(this.app, this.id, {super.key, this.fit = BoxFit.cover});
  final App app;
  final String id;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: app.own.picture(id),
        builder: (_, s) => s.data == null ? const SizedBox() : Image.memory(s.data!, fit: fit, width: double.infinity, height: double.infinity, gaplessPlayback: true),
      );
}

/// Mixes any colour with three sliders.
class AnyColour extends StatefulWidget {
  const AnyColour({super.key, required this.onPick});
  final ValueChanged<String> onPick;

  @override
  State<AnyColour> createState() => _AnyColourState();
}

class _AnyColourState extends State<AnyColour> {
  HSVColor _c = const HSVColor.fromAHSV(1, 30, .35, .85);

  @override
  Widget build(BuildContext context) {
    Widget slider(String label, double v, double max, HSVColor Function(double) set) => Row(children: [
          SizedBox(width: 84, child: Text(label)),
          Expanded(child: Slider(value: v, max: max, onChanged: (n) => setState(() => _c = set(n)))),
        ]);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Text('Mix your own', style: TextStyle(fontWeight: FontWeight.w700)),
      slider('Colour', _c.hue, 360, _c.withHue),
      slider('Strength', _c.saturation, 1, _c.withSaturation),
      slider('Brightness', _c.value, 1, _c.withValue),
      Row(children: [
        Expanded(child: Container(height: 52, decoration: BoxDecoration(color: _c.toColor(), borderRadius: BorderRadius.circular(12), border: Border.all(color: line)))),
        const SizedBox(width: 12),
        FilledButton(onPressed: () => widget.onPick(hexOf(_c.toColor())), child: const Text('Use this')),
      ]),
    ]);
  }
}
