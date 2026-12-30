import 'dart:convert';
import 'dart:io';
import 'dart:typed_data' show BytesBuilder;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../core/edit.dart';
import '../core/models.dart';
import '../data/app.dart';
import 'edit_panel.dart';
import 'editor.dart';
import 'engine.dart';
import 'report.dart';
import 'say_it.dart';
import 'shared_home.dart';
import 'theme.dart' show length;

/// The home in 3D, to walk through and to change. Pops with the plan and style as they are then.
class ViewerPage extends StatefulWidget {
  const ViewerPage({super.key, required this.app, required this.plan, required this.style});
  final App app;
  final HomePlan plan;
  final HomeStyle style;

  @override
  State<ViewerPage> createState() => _ViewerPageState();
}

class _ViewerPageState extends State<ViewerPage> {
  late HomeStyle _style = widget.style;
  late final Editor _editor = Editor(widget.plan)..addListener(_changed);
  late final Engine _engine;
  late HomePlan _shown = widget.plan;
  bool _ready = false, _editing = false, _vr = false, _filming = false;
  final _share100 = ValueNotifier(0);
  final _film = BytesBuilder(copy: false);
  final _album = <AlbumPage>[];
  bool _brochure = false, _collecting = false;

  @override
  void initState() {
    super.initState();
    _engine = Engine(widget.app.own, onMessage: _onMessage, onLoaded: () async {
      await _engine.sendPictures(_editor.plan);
      await _engine.run('loadPlan(${jsonEncode(Engine.json(_editor.plan, _style))})');
    });
  }

  @override
  void dispose() {
    if (_vr) _rotate(false);
    _editor.dispose();
    _share100.dispose();
    super.dispose();
  }

  Future<void> _changed() async {
    setState(() {});
    if (!_ready) return;
    final plan = _editor.plan;
    if (!identical(plan, _shown)) {
      _shown = plan;
      await _engine.sendPictures(plan);
      await _engine.run('updatePlan(${jsonEncode(Engine.json(plan, _style))})');
    }
    if (_editing) await _engine.run('selectBox(${jsonEncode(_editor.box)})');
  }

  void _onMessage(Map<String, dynamic> m) {
    if (!mounted) return;
    double number(String key) => (m[key] as num).toDouble();
    switch (m['type']) {
      case 'style':
        _style = HomeStyle.values.byName(m['style'] as String);
      case 'elevation':
        final id = m['elevation'] as String;
        _editor.apply(_editor.plan.withBrief(_editor.plan.brief.elevated(id)));
      case 'nosensor':
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('This phone cannot tell how it is held. Drag to look around.')));
      case 'ready':
        setState(() => _ready = true);
      case 'photo':
        _share(base64Decode((m['data'] as String).split(',').last));
      case 'packs':
        _shareHome([for (final n in m['names'] as List) n as String]);
      case 'albumPage':
        _album.add((jpeg: base64Decode((m['data'] as String).split(',').last), room: _editor.plan.floors[m['level'] as int].room(m['id'] as String), level: m['level'] as int));
        _share100.value = m['share'] as int;
      case 'album':
        _albumDone(m['stopped'] == true);
      case 'filming':
        _share100.value = m['share'] as int;
      case 'filmPart':
        _film.add(base64Decode(m['data'] as String));
      case 'film':
        _filmed(m);
      case 'pick' when _editing:
        _editor.pick = m['none'] == true
            ? null
            : _editor.touched(m['level'] as int, m['item'] as int?, number('x'), number('y'), number('h'),
                [for (final v in m['n'] as List) (v as num).toDouble()], m['mat'] as String? ?? '');
      case 'move' when _editing:
        _editor.level = m['level'] as int;
        final f = _editor.floor.furniture.elementAtOrNull(m['item'] as int);
        if (f == null) return;
        final to = snap(_editor.floor, f.moved(number('x'), number('y')));
        if (!_editor.apply(placeFurniture(_editor.plan, _editor.level, f, to), pick: ItemPick(to))) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(const SnackBar(content: Text('It cannot stand there.')));
          // Puts the piece back where it was.
          _engine.run('updatePlan(${jsonEncode(Engine.json(_editor.plan, _style))});selectBox(${jsonEncode(_editor.box)})');
        }
    }
  }

  static void _rotate(bool on) {
    SystemChrome.setPreferredOrientations(on ? [DeviceOrientation.landscapeLeft] : []);
    SystemChrome.setEnabledSystemUIMode(on ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge);
  }

  Future<void> _headset(bool on) async {
    if (on) {
      final yes = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Walk through in VR'),
          content: const Text('Put the phone in any VR box or Cardboard headset. Turn your head to look around, and touch the screen or press the headset button to walk. The back gesture ends it.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Start')),
          ],
        ),
      );
      if (!(yes ?? false) || !mounted) return;
    }
    setState(() => _vr = on);
    _rotate(on);
    await _engine.run('setVR($on)');
  }

  void _edit(bool on) {
    _editing = on;
    _engine.run('setEdit($on)');
    _editor.pick = null;
  }

  void _startFilm() {
    _film.clear();
    _filming = true;
    _engine.run('startFilm()');
    _progress('Recording the walkthrough', 'Getting the video ready…', 'Keep the app open. You can send the video on WhatsApp when it is done.', 'stopFilm()');
  }

  void _startAlbum({required bool brochure}) {
    _album.clear();
    _brochure = brochure;
    _collecting = true;
    _engine.run('takeAlbum()');
    _progress('Taking pictures of the home', brochure ? 'Getting the brochure ready…' : 'Getting the pictures ready…', 'Keep the app open. This takes a few seconds for each room.', 'stopAlbum()');
  }

  Future<void> _albumDone(bool stopped) async {
    if (!_collecting) return;
    _collecting = false;
    if (stopped || _album.isEmpty) return Navigator.pop(context);
    _share100.value = 100;
    final plan = _editor.plan, store = widget.app.store;
    try {
      final dir = (await getTemporaryDirectory()).path;
      final files = <XFile>[];
      if (_brochure) {
        final f = File('$dir/home-brochure.pdf');
        await f.writeAsBytes(await buildBrochure(plan, plan.title, _album, unit: store.unit, firm: store.firm));
        files.add(XFile(f.path, mimeType: 'application/pdf'));
      } else {
        for (final (i, p) in _album.indexed) {
          final f = File('$dir/home-${i + 1}.jpg');
          await f.writeAsBytes(p.jpeg);
          files.add(XFile(f.path, mimeType: 'image/jpeg'));
        }
      }
      if (!mounted) return;
      Navigator.pop(context);
      await SharePlus.instance.share(ShareParams(files: files));
    } catch (e) {
      debugPrint('Sharing failed: $e');
      if (mounted) {
        Navigator.popUntil(context, (r) => r is! ModalBottomSheetRoute);
        _tell('Could not share the pictures.');
      }
    }
    _album.clear();
  }

  Future<void> _shareHome(List<String> packs) async {
    final plan = _editor.plan, b = plan.brief, store = widget.app.store;
    try {
      final file = await writeSharedHome(File('${(await getTemporaryDirectory()).path}/3d-home.html'), plan, _style,
          packs: packs, own: widget.app.own, title: '${plan.title}, ${length(b.width, unit: store.unit)} × ${length(b.depth, unit: store.unit)}', about: store.firm);
      await SharePlus.instance.share(ShareParams(files: [XFile(file.path, mimeType: 'text/html')]));
    } catch (e) {
      debugPrint('Sharing failed: $e');
      if (mounted) _tell('Could not share the 3D home.');
    }
  }

  void _tell(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _shareMenu() async {
    final go = await showModalBottomSheet<VoidCallback>(context: context, showDragHandle: true, isScrollControlled: true, builder: (c) => ShareMenu(
          picture: () => _engine.run('takePhoto()'),
          album: () => _startAlbum(brochure: false),
          brochure: () => _startAlbum(brochure: true),
          video: _startFilm,
          home: () {
            _tell('Packing the 3D home…');
            _engine.run('sharePacks()');
          },
        ));
    if (mounted) go?.call();
  }

  /// A sheet that stays until the engine is done. [stop] is what ends it early.
  void _progress(String doing, String ready, String about, String stop) {
    _share100.value = 0;
    showModalBottomSheet<void>(
      context: context,
      isDismissible: false,
      enableDrag: false,
      barrierColor: Colors.transparent,
      builder: (c) => PopScope(
        canPop: false,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
            child: ValueListenableBuilder(
              valueListenable: _share100,
              builder: (_, v, _) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(v >= 100 ? ready : '$doing: $v%', style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 10),
                LinearProgressIndicator(value: v >= 100 ? null : v / 100),
                const SizedBox(height: 10),
                Text(about),
                Align(alignment: Alignment.centerRight, child: TextButton(onPressed: v >= 100 ? null : () => _engine.run(stop), child: const Text('Stop'))),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _filmed(Map<String, dynamic> m) async {
    if (!_filming) return;
    _filming = false;
    Navigator.pop(context);
    final bytes = _film.takeBytes(), kind = m['kind'] as String?;
    if (m['stopped'] == true) return;
    if (kind == null || bytes.length != m['size']) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m['error'] as String? ?? 'The video could not be made.')));
      return;
    }
    try {
      final file = File('${(await getTemporaryDirectory()).path}/home-walkthrough.${kind.split('/').last}');
      await file.writeAsBytes(bytes);
      await SharePlus.instance.share(ShareParams(files: [XFile(file.path, mimeType: kind)]));
    } catch (e) {
      debugPrint('Sharing failed: $e');
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not share the video.')));
    }
  }

  Future<void> _share(Uint8List photo) async {
    try {
      await SharePlus.instance.share(ShareParams(
        files: [XFile.fromData(photo, mimeType: 'image/jpeg')],
        fileNameOverrides: const ['home-3d.jpg'],
      ));
    } catch (e) {
      debugPrint('Sharing failed: $e');
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not share the picture.')));
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          _vr ? _headset(false) : _editing ? _edit(false) : Navigator.pop(context, (plan: _editor.plan, style: _style));
        },
        child: Scaffold(
          appBar: _vr ? null : AppBar(title: Text(_editing ? 'Edit' : '3D'), actions: [
            if (_editing) IconButton(tooltip: 'Type a change', icon: const Icon(Icons.chat_outlined), onPressed: () => sayIt(context, _editor)),
            if (_editing || _editor.canUndo) IconButton(tooltip: 'Undo', icon: const Icon(Icons.undo), onPressed: _editor.canUndo ? _editor.undo : null),
            if (_editing || _editor.canRedo) IconButton(tooltip: 'Redo', icon: const Icon(Icons.redo), onPressed: _editor.canRedo ? _editor.redo : null),
            if (!_editing) IconButton(tooltip: 'Walk through in a VR headset', icon: const Icon(Icons.vrpano_outlined), onPressed: _ready ? () => _headset(true) : null),
            if (!_editing) IconButton(tooltip: 'Share', icon: const Icon(Icons.share_outlined), onPressed: _ready ? _shareMenu : null),
            TextButton.icon(
              onPressed: _ready ? () => _edit(!_editing) : null,
              icon: Icon(_editing ? Icons.check : Icons.edit_outlined),
              label: Text(_editing ? 'Done' : 'Edit'),
            ),
            const SizedBox(width: 4),
          ]),
          body: SafeArea(top: false, left: !_vr, right: !_vr, bottom: !_editing && !_vr, child: WebViewWidget(controller: _engine.web)),
          bottomNavigationBar: _editing ? EditPanel(editor: _editor, app: widget.app, hint: 'Tap anything in the home to change it') : null,
        ),
      );
}

/// The ways to send a home to someone else. Pops with the one chosen.
class ShareMenu extends StatelessWidget {
  const ShareMenu({super.key, required this.picture, required this.album, required this.brochure, required this.video, required this.home});
  final VoidCallback picture, album, brochure, video, home;

  @override
  Widget build(BuildContext context) => SafeArea(
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (final (icon, title, about, go) in [
              (Icons.view_in_ar_outlined, '3D home', 'One file. Anyone can walk through it in a browser, without this app', home),
              (Icons.menu_book_outlined, 'Brochure', 'A PDF with the front, the plans and every room', brochure),
              (Icons.photo_library_outlined, 'Pictures of every room', 'To send on WhatsApp', album),
              (Icons.photo_camera_outlined, 'Picture of this view', 'Just what you see now', picture),
              (Icons.videocam_outlined, 'Video', 'A walk through the home', video),
            ])
              ListTile(leading: Icon(icon), title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)), subtitle: Text(about), onTap: () => Navigator.pop(context, go)),
            const SizedBox(height: 8),
          ]),
        ),
      );
}
