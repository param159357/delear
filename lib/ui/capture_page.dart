import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import '../core/edit.dart';
import '../core/models.dart';
import '../data/app.dart';
import '../data/cutout.dart';
import '../data/own_items.dart';
import 'finishes.dart';
import 'length_field.dart';
import 'theme.dart';

/// Turns a photo into furniture, a tile or a wall colour. Pops with the new item.
class CapturePage extends StatefulWidget {
  const CapturePage({super.key, required this.app, required this.kind});
  final App app;
  final OwnKind kind;

  @override
  State<CapturePage> createState() => _CapturePageState();
}

class _CapturePageState extends State<CapturePage> {
  Uint8List? _photo;
  double _ratio = 1; // height over width of the photo
  Cutout? _piece;
  String? _colour;
  bool _busy = false;
  String? _problem;

  // Furniture.
  final _w = LengthController(), _d = LengthController(), _h = LengthController();
  int _model = -1; // -1 stands the photo itself in the room
  final _name = TextEditingController();

  // Tiles: the corner and side of the cut square, as shares of the photo.
  Offset _corner = const Offset(.2, .2);
  double _side = .6;
  final _tile = LengthController(2);

  Unit get _unit => widget.app.store.unit;

  @override
  void initState() {
    super.initState();
    _recover();
  }

  @override
  void dispose() {
    for (final c in [_w, _d, _h, _tile]) {
      c.dispose();
    }
    _name.dispose();
    super.dispose();
  }

  /// Phones short of memory may close the app behind the camera. The photo is not lost.
  Future<void> _recover() async {
    try {
      final lost = await ImagePicker().retrieveLostData();
      if (lost.file != null && mounted && _photo == null) await _use(lost.file!);
    } catch (e) {
      debugPrint('Nothing to recover: $e');
    }
  }

  Future<void> _take(ImageSource from) async {
    try {
      final file = await ImagePicker().pickImage(source: from, maxWidth: 1600, maxHeight: 1600);
      if (file != null && mounted) await _use(file);
    } catch (e) {
      debugPrint('No photo: $e');
      if (mounted) setState(() => _problem = 'The photo could not be opened. Please try again.');
    }
  }

  Future<void> _use(XFile file) async {
    setState(() {
      _busy = true;
      _problem = null;
    });
    final photo = await compute(upright, await file.readAsBytes());
    if (!mounted) return;
    if (photo == null) {
      return setState(() {
        _busy = false;
        _problem = 'This picture could not be read. Please try another.';
      });
    }
    final size = await decodeImageFromList(photo);
    Cutout? piece;
    if (widget.kind == OwnKind.piece) {
      final f = File('${(await getTemporaryDirectory()).path}/piece.jpg');
      await f.writeAsBytes(photo);
      piece = await cutOut(photo, f.path);
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _photo = photo;
      _ratio = size.height / size.width;
      _side = math.min(.6, .6 * _ratio);
      _piece = piece;
      _colour = piece?.color;
      if (widget.kind == OwnKind.piece) {
        if (piece == null) {
          _problem = 'The furniture could not be told apart from its background. Try again in good light, with a plain wall behind it.';
        } else {
          _w.feet = 4;
          _d.feet = 2;
          _h.feet = double.parse((4 * piece.ratio).toStringAsFixed(1));
        }
      }
    });
  }

  Future<void> _touchColour(Offset at) async {
    final c = await compute(colourAt, (_photo!, at.dx, at.dy));
    if (c != null && mounted) setState(() => _colour = c);
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    final id = 'own${DateTime.now().microsecondsSinceEpoch}', name = _name.text.trim();
    try {
      final OwnItem item;
      Uint8List? picture;
      switch (widget.kind) {
        case OwnKind.colour:
          item = OwnItem(id: id, kind: OwnKind.colour, name: name.isEmpty ? 'My colour' : name, color: _colour);
        case OwnKind.tile:
          picture = await compute(cropTile, (_photo!, _corner.dx, _corner.dy, _side));
          if (picture == null) throw StateError('no tile');
          item = OwnItem(id: id, kind: OwnKind.tile, name: name.isEmpty ? 'My tile' : name, w: (_tile.feet ?? 2).clamp(.25, 10));
        case OwnKind.piece:
          picture = _piece!.png;
          final m = _model < 0 ? null : catalogue[_model];
          item = OwnItem(
              id: id, kind: OwnKind.piece, name: name.isEmpty ? m?.$1 ?? 'My furniture' : name, type: m?.$2 ?? 'photo', color: m == null ? null : _colour,
              w: (_w.feet ?? 4).clamp(.5, 15), d: (_d.feet ?? 2).clamp(.3, 15), h: (_h.feet ?? 3).clamp(.3, 9));
      }
      await widget.app.own.add(item, picture);
      if (mounted) Navigator.pop(context, item);
    } catch (e) {
      debugPrint('Could not keep the item: $e');
      if (mounted) {
        setState(() {
          _busy = false;
          _problem = 'This could not be saved. Check that your phone has free space.';
        });
      }
    }
  }

  bool get _done => switch (widget.kind) { OwnKind.colour => _colour != null, OwnKind.tile => _photo != null, OwnKind.piece => _piece != null };

  @override
  Widget build(BuildContext context) {
    final (title, help) = switch (widget.kind) {
      OwnKind.piece => ('Furniture from a photo', 'Stand straight in front of the piece so all of it is in the picture. A plain wall behind it works best.'),
      OwnKind.tile => ('Tile from a photo', 'Hold the phone flat above one tile, in even light and without your shadow.'),
      OwnKind.colour => ('Colour from a photo', 'Photograph a wall, a shade card or a fabric. Daylight gives the truest colour.'),
    };
    final photo = _photo;
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
        if (photo == null || _problem != null) Padding(padding: const EdgeInsets.only(bottom: 16), child: Text(help, style: const TextStyle(fontSize: 16, height: 1.45))),
        if (_problem != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Semantics(liveRegion: true, child: Text(_problem!, style: TextStyle(color: Theme.of(context).colorScheme.error, fontWeight: FontWeight.w600))),
          ),
        if (_busy)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 60),
            child: Column(children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 14),
              Text(widget.kind == OwnKind.piece ? 'Cutting out the furniture…' : 'One moment…'),
            ]),
          )
        else ...[
          if (photo != null) ..._result(photo),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: OutlinedButton.icon(onPressed: () => _take(ImageSource.camera), icon: const Icon(Icons.photo_camera_outlined), label: Text(photo == null ? 'Take photo' : 'Retake'))),
            const SizedBox(width: 12),
            Expanded(child: OutlinedButton.icon(onPressed: () => _take(ImageSource.gallery), icon: const Icon(Icons.photo_library_outlined), label: const Text('Gallery'))),
          ]),
        ],
      ]),
      bottomNavigationBar: !_done || _busy
          ? null
          : SafeArea(child: Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 12), child: FilledButton(onPressed: _save, child: const Text('Save and use')))),
    );
  }

  List<Widget> _result(Uint8List photo) {
    final name = Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: TextField(controller: _name, maxLength: 30, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(labelText: 'Name (optional)', counterText: '')),
    );
    Widget framed(Widget child) => Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 380),
            child: AspectRatio(aspectRatio: 1 / _ratio, child: ClipRRect(borderRadius: BorderRadius.circular(14), child: child)),
          ),
        );
    switch (widget.kind) {
      case OwnKind.colour:
        return [
          framed(LayoutBuilder(
            builder: (_, box) => GestureDetector(
              onTapDown: (e) => _touchColour(Offset(e.localPosition.dx / box.maxWidth, e.localPosition.dy / box.maxHeight)),
              child: Image.memory(photo, fit: BoxFit.fill),
            ),
          )),
          const SizedBox(height: 12),
          Row(children: [
            Container(
              width: 64, height: 64,
              decoration: BoxDecoration(color: _colour == null ? paper : parseColor(_colour!), borderRadius: BorderRadius.circular(12), border: Border.all(color: line)),
            ),
            const SizedBox(width: 14),
            Expanded(child: Text(_colour == null ? 'Touch the colour you want in the photo.' : 'This is your colour. Touch another spot to change it.')),
          ]),
          name,
        ];
      case OwnKind.tile:
        return [
          framed(LayoutBuilder(builder: (_, box) {
            final side = _side * box.maxWidth;
            return GestureDetector(
              onPanUpdate: (e) => setState(() => _corner = Offset(
                  (_corner.dx + e.delta.dx / box.maxWidth).clamp(0, 1 - _side), (_corner.dy + e.delta.dy / box.maxHeight).clamp(0, math.max(0, 1 - side / box.maxHeight)))),
              child: Stack(fit: StackFit.expand, children: [
                Image.memory(photo, fit: BoxFit.fill),
                CustomPaint(painter: _Cut(Rect.fromLTWH(_corner.dx * box.maxWidth, _corner.dy * box.maxHeight, side, side))),
              ]),
            );
          })),
          const SizedBox(height: 10),
          const Text('Drag the yellow square over one tile, and set its size below.'),
          Slider(
            value: _side, min: .12, max: math.min(1, _ratio),
            onChanged: (v) => setState(() {
              _side = v;
              _corner = Offset(_corner.dx.clamp(0, 1 - v), _corner.dy.clamp(0, math.max(0, 1 - v / _ratio)));
            }),
          ),
          const SizedBox(height: 8),
          LengthField(controller: _tile, label: 'Real side of the tile', unit: _unit),
          name,
        ];
      case OwnKind.piece:
        final piece = _piece;
        if (piece == null) return [framed(Image.memory(photo, fit: BoxFit.fill))];
        return [
          Container(
            height: 240,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: line)),
            child: Image.memory(piece.png, fit: BoxFit.contain),
          ),
          const SizedBox(height: 14),
          const Text('How should it look in 3D?', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          DropdownButtonFormField<int>(
            initialValue: _model,
            isExpanded: true,
            items: [
              const DropdownMenuItem(value: -1, child: Text('My photo, standing in the room')),
              for (final (i, c) in catalogue.indexed)
                if (!Furniture.onWalls.contains(c.$2)) DropdownMenuItem(value: i, child: Text('3D ${c.$1.toLowerCase()} in this colour')),
            ],
            onChanged: (v) => setState(() {
              _model = v ?? -1;
              if (_model >= 0) {
                _w.feet = catalogue[_model].$3;
                _d.feet = catalogue[_model].$4;
              }
            }),
          ),
          const SizedBox(height: 6),
          Text(_model < 0
              ? 'One photo shows only the front, so the back and sides are filled in. It looks best seen from the front.'
              : 'A full 3D model from every side, in the colour of your photo.'),
          const SizedBox(height: 14),
          // New boxes when the numbers were filled in for a model.
          Row(key: ValueKey(_model), children: [
            Expanded(child: LengthField(controller: _w, label: 'Width', unit: _unit)),
            const SizedBox(width: 8),
            Expanded(child: LengthField(controller: _d, label: 'Depth', unit: _unit)),
          ]),
          if (_model < 0) Padding(padding: const EdgeInsets.only(top: 10), child: LengthField(controller: _h, label: 'Height', unit: _unit)),
          name,
        ];
    }
  }
}

/// Dims everything around the square that becomes the tile.
class _Cut extends CustomPainter {
  _Cut(this.square);
  final Rect square;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(Offset.zero & size)
          ..addRect(square),
        Paint()..color = Colors.black54);
    canvas.drawRect(
        square,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = sun);
  }

  @override
  bool shouldRepaint(_Cut old) => old.square != square;
}
