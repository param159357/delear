import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../core/dxf.dart';
import '../core/models.dart';
import '../data/app.dart';
import '../data/project_store.dart';
import 'cost_sheet.dart';
import 'edit_page.dart';
import 'engine.dart';
import 'pictures.dart';
import 'plan_painter.dart';
import 'pro_page.dart';
import 'report.dart';
import 'results_page.dart';
import 'review_page.dart';
import 'share_sheet.dart';
import 'theme.dart';
import 'viewer_page.dart';

/// The 2D plan of one design, with the way into 3D.
class PlanPage extends StatefulWidget {
  const PlanPage({super.key, required this.app, required this.plan, this.projectId, this.keep = false});
  final App app;
  final HomePlan plan;
  final String? projectId;

  /// Saves the design as soon as it is shown.
  final bool keep;

  @override
  State<PlanPage> createState() => _PlanPageState();
}

class _PlanPageState extends State<PlanPage> {
  int _level = 0;
  bool _busy = false, _picture = Engine.available;

  @override
  void initState() {
    super.initState();
    if (widget.keep) WidgetsBinding.instance.addPostFrameCallback((_) => _keep());
  }
  late HomePlan _plan = widget.plan;
  late String? _id = widget.projectId;
  late HomeStyle _style = _store.byId(_id ?? '')?.style ?? widget.plan.brief.style;

  ProjectStore get _store => widget.app.store;
  Project? get _saved => _store.byId(_id ?? '');

  void _tell(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  /// Uses one of the free properties, or offers the paid plan.
  Future<bool> _allowed() async {
    // A design that was saved stays usable whatever happens to the plan.
    if (_saved != null) return true;
    final access = widget.app.access, isNew = !access.isOpen(_plan.brief);
    if (await access.open(_plan.brief)) {
      if (isNew && mounted) {
        _tell(access.left == 0 ? 'This was your last free property.' : 'Free properties left: ${access.left}');
      }
      return true;
    }
    if (!mounted) return false;
    await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => ProPage(app: widget.app)));
    return access.isOpen(_plan.brief);
  }

  Future<void> _write(Project p) async {
    try {
      await _store.save(p);
      if (mounted) setState(() => _id = p.id);
    } catch (e) {
      debugPrint('Save failed: $e');
      if (mounted) _tell('Could not save. Check that your phone has free space.');
    }
  }

  String get _title {
    final b = _plan.brief;
    return b.bedrooms == 0 ? 'My ${b.isFlat ? 'flat' : 'house'}' : '${b.bedrooms} BHK ${b.isFlat ? 'flat' : 'house'}';
  }

  /// Work done by hand is never left unsaved.
  Future<void> _keep() async {
    final saved = _saved, now = DateTime.now();
    if (saved != null) return _write(saved.copyWith(plan: _plan, style: _style));
    await _write(Project(id: '${now.microsecondsSinceEpoch}', name: _title, plan: _plan, savedAt: now, style: _style));
    if (mounted && _saved != null) _tell('Saved to My designs');
  }

  Future<void> _save() async {
    if (!await _allowed() || !mounted) return;
    final field = TextEditingController(text: _title);
    final name = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Name this design'),
        content: TextField(controller: field, autofocus: true, maxLength: 40, textCapitalization: TextCapitalization.sentences),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, field.text.trim()), child: const Text('Save')),
        ],
      ),
    );
    if (name == null || !mounted) return;
    final now = DateTime.now();
    await _write(Project(id: '${now.microsecondsSinceEpoch}', name: name.isEmpty ? 'My home' : name, plan: _plan, savedAt: now, style: _style));
    if (mounted && _saved != null) _tell('Saved to My designs');
  }

  Future<void> _edit() async {
    if (!await _allowed() || !mounted) return;
    final next = await Navigator.push(context, MaterialPageRoute<HomePlan>(builder: (_) => EditPage(app: widget.app, plan: _plan, level: _level)));
    if (next == null || identical(next, _plan)) return;
    setState(() {
      _plan = next;
      _level = _level.clamp(0, next.floors.length - 1);
    });
    await _keep();
  }

  Future<void> _open3d() async {
    if (!await _allowed() || !mounted) return;
    final back = await Navigator.push(
        context, MaterialPageRoute<({HomePlan plan, HomeStyle style})>(builder: (_) => ViewerPage(app: widget.app, plan: _plan, style: _style)));
    if (back == null) return;
    final edited = !identical(back.plan, _plan), restyled = back.style != _style;
    setState(() {
      _plan = back.plan;
      _style = back.style;
      _level = _level.clamp(0, _plan.floors.length - 1);
    });
    if (edited || restyled && _saved != null) await _keep();
  }

  Future<void> _share() async {
    if (!await _allowed() || !mounted) return;
    final parts = await chooseParts(context, _store, pictures: Engine.available);
    if (parts == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final plan = _plan, style = _style;
      if (parts.cad) {
        await SharePlus.instance.share(ShareParams(files: [XFile.fromData(ascii.encode(toDxf(plan)), mimeType: 'application/dxf')], fileNameOverrides: const ['home-plan.dxf']));
        if (mounted) setState(() => _busy = false);
        return;
      }
      final pictures = [for (var i = 0; i < plan.floors.length; i++) parts.pictures ? (await widget.app.pictures.wait(plan, i, style))?.bytes : null];
      final pdf = await buildReport(plan, _saved?.name ?? plan.title, unit: _store.unit, parts: parts, pictures: pictures);
      await SharePlus.instance.share(ShareParams(files: [XFile.fromData(pdf, mimeType: 'application/pdf')], fileNameOverrides: const ['home-plan.pdf']));
    } catch (e) {
      debugPrint('Sharing failed: $e');
      if (mounted) _tell('Could not create the file. Please try again.');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _review(int tab) async {
    if (!await _allowed() || !mounted) return;
    final next = await Navigator.push(context, MaterialPageRoute<HomePlan>(builder: (_) => ReviewPage(app: widget.app, plan: _plan, tab: tab, level: _level)));
    if (next == null || identical(next, _plan)) return;
    setState(() => _plan = next);
    await _keep();
  }

  void _scores() {
    final dark = darkRooms(_plan);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${_plan.score.total}/100', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            ScoreBars(_plan),
            const SizedBox(height: 10),
            Highlights(_plan, count: 6),
            const SizedBox(height: 14),
            if (dark.isNotEmpty) ...[
              Text('No window: ${dark.join(', ')}. Ask your architect about a light shaft there.', style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 10),
            ],
            const Text(disclaimer),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = _plan, unit = _store.unit;
    return Scaffold(
      appBar: AppBar(title: Text(_saved?.name ?? p.title), actions: [
        IconButton(tooltip: 'Scores', icon: const Icon(Icons.insights_outlined), onPressed: _scores),
        IconButton(tooltip: 'Share the plan', icon: const Icon(Icons.share_outlined), onPressed: _busy ? null : _share),
        if (_saved == null) IconButton(tooltip: 'Save design', icon: const Icon(Icons.bookmark_add_outlined), onPressed: _save),
      ]),
      body: PictureStudio(
        app: widget.app,
        child: Column(children: [
        if (_busy) const LinearProgressIndicator(semanticsLabel: 'Creating the PDF'),
        if (Engine.available)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: const [ButtonSegment(value: true, label: Text('Furnished view')), ButtonSegment(value: false, label: Text('2D plan'))],
              selected: {_picture},
              onSelectionChanged: (v) => setState(() => _picture = v.first),
            ),
          ),
        if (p.floors.length > 1) FloorPicker(count: p.floors.length, level: _level, onChanged: (v) => setState(() => _level = v)),
        Expanded(
          child: InteractiveViewer(
            maxScale: 6,
            child: Semantics(
              label: 'Floor plan: ${[for (final r in p.floors[_level].rooms) '${r.name} ${length(r.w - .5, unit: unit)} by ${length(r.d - .5, unit: unit)}'].join(', ')}',
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: _picture
                    ? FloorView(app: widget.app, plan: p, level: _level, style: _style)
                    : CustomPaint(size: Size.infinite, painter: PlanPainter(p, _level, unit: unit)),
              ),
            ),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          child: Row(spacing: 8, children: [
            for (final (i, icon, label) in const [(0, Icons.fact_check_outlined, 'Home check'), (1, Icons.explore_outlined, 'Vastu'), (2, Icons.electrical_services, 'Wiring'), (3, Icons.inventory_2_outlined, 'Materials')])
              ActionChip(avatar: Icon(icon, size: 18, color: ink), label: Text(label), onPressed: () => _review(i)),
          ]),
        ),
        Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 0), child: CostBar(plan: p, unit: unit)),
        ]),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(children: [
            OutlinedButton.icon(onPressed: _edit, icon: const Icon(Icons.edit_outlined), label: const Text('Edit')),
            const SizedBox(width: 12),
            Expanded(child: FilledButton.icon(onPressed: _open3d, icon: const Icon(Icons.view_in_ar), label: const Text('Explore in 3D'))),
          ]),
        ),
      ),
    );
  }
}

class FloorPicker extends StatelessWidget {
  const FloorPicker({super.key, required this.count, required this.level, required this.onChanged});
  final int count, level;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => SegmentedButton<int>(
        showSelectedIcon: false,
        segments: [for (var i = 0; i < count; i++) ButtonSegment(value: i, label: Text(floorName(i)))],
        selected: {level},
        onSelectionChanged: (v) => onChanged(v.first),
      );
}
