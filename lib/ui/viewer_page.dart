import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../core/edit.dart';
import '../core/models.dart';
import '../data/app.dart';
import 'edit_panel.dart';
import 'editor.dart';
import 'engine.dart';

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
  bool _ready = false, _editing = false;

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
    _editor.dispose();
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
      case 'ready':
        setState(() => _ready = true);
      case 'photo':
        _share(base64Decode((m['data'] as String).split(',').last));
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

  void _edit(bool on) {
    _editing = on;
    _engine.run('setEdit($on)');
    _editor.pick = null;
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
          _editing ? _edit(false) : Navigator.pop(context, (plan: _editor.plan, style: _style));
        },
        child: Scaffold(
          appBar: AppBar(title: Text(_editing ? 'Change in 3D' : '3D view'), actions: [
            if (_editing || _editor.canUndo) IconButton(tooltip: 'Undo', icon: const Icon(Icons.undo), onPressed: _editor.canUndo ? _editor.undo : null),
            if (_editing || _editor.canRedo) IconButton(tooltip: 'Redo', icon: const Icon(Icons.redo), onPressed: _editor.canRedo ? _editor.redo : null),
            if (!_editing)
              IconButton(tooltip: 'Share a picture of this view', icon: const Icon(Icons.photo_camera_outlined), onPressed: _ready ? () => _engine.run('takePhoto()') : null),
            TextButton.icon(
              onPressed: _ready ? () => _edit(!_editing) : null,
              icon: Icon(_editing ? Icons.check : Icons.edit_outlined),
              label: Text(_editing ? 'Done' : 'Edit'),
            ),
            const SizedBox(width: 4),
          ]),
          body: SafeArea(top: false, bottom: !_editing, child: WebViewWidget(controller: _engine.web)),
          bottomNavigationBar: _editing ? EditPanel(editor: _editor, app: widget.app, hint: 'Tap anything in the home to change it') : null,
        ),
      );
}
