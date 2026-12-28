import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../core/models.dart';
import '../data/app.dart';
import '../data/project_store.dart';
import 'cost_sheet.dart';
import 'edit_page.dart';
import 'plan_painter.dart';
import 'pro_page.dart';
import 'report.dart';
import 'results_page.dart';
import 'theme.dart';
import 'viewer_page.dart';

/// The 2D plan of one design, with the way into 3D.
class PlanPage extends StatefulWidget {
  const PlanPage({super.key, required this.app, required this.plan, this.projectId});
  final App app;
  final HomePlan plan;
  final String? projectId;

  @override
  State<PlanPage> createState() => _PlanPageState();
}

class _PlanPageState extends State<PlanPage> {
  int _level = 0;
  bool _busy = false;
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

  Future<void> _save() async {
    if (!await _allowed() || !mounted) return;
    final b = _plan.brief;
    final field = TextEditingController(text: '${b.bedrooms} BHK ${b.isFlat ? 'flat' : 'house'}');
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
    final next = await Navigator.push(context, MaterialPageRoute<HomePlan>(builder: (_) => EditPage(plan: _plan, level: _level, metric: _store.metric)));
    if (next == null || identical(next, _plan)) return;
    setState(() => _plan = next);
    final saved = _saved;
    if (saved != null) await _write(saved.copyWith(plan: next));
  }

  Future<void> _open3d() async {
    if (!await _allowed() || !mounted) return;
    final style = await Navigator.push(context, MaterialPageRoute<HomeStyle>(builder: (_) => ViewerPage(plan: _plan, style: _style)));
    if (style == null || style == _style) return;
    _style = style;
    final saved = _saved;
    if (saved != null) await _write(saved.copyWith(style: style));
  }

  Future<void> _share() async {
    if (!await _allowed() || !mounted) return;
    setState(() => _busy = true);
    try {
      final pdf = await buildReport(_plan, _saved?.name ?? _plan.title, metric: _store.metric);
      await SharePlus.instance.share(ShareParams(files: [XFile.fromData(pdf, mimeType: 'application/pdf')], fileNameOverrides: const ['home-plan.pdf']));
    } catch (e) {
      debugPrint('PDF failed: $e');
      if (mounted) _tell('Could not create the PDF. Please try again.');
    }
    if (mounted) setState(() => _busy = false);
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
    final p = _plan, metric = _store.metric;
    return Scaffold(
      appBar: AppBar(title: Text(_saved?.name ?? p.title), actions: [
        IconButton(tooltip: 'Scores', icon: const Icon(Icons.insights_outlined), onPressed: _scores),
        IconButton(tooltip: 'Share as PDF', icon: const Icon(Icons.share_outlined), onPressed: _busy ? null : _share),
        if (_saved == null) IconButton(tooltip: 'Save design', icon: const Icon(Icons.bookmark_add_outlined), onPressed: _save),
      ]),
      body: Column(children: [
        if (p.floors.length > 1) FloorPicker(count: p.floors.length, level: _level, onChanged: (v) => setState(() => _level = v)),
        Expanded(
          child: InteractiveViewer(
            maxScale: 6,
            child: Semantics(
              label: 'Floor plan: ${[for (final r in p.floors[_level].rooms) '${r.name} ${length(r.w - .5, metric: metric)} by ${length(r.d - .5, metric: metric)}'].join(', ')}',
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: CustomPaint(size: Size.infinite, painter: PlanPainter(p, _level, metric: metric)),
              ),
            ),
          ),
        ),
        Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 0), child: CostBar(plan: p, metric: metric)),
      ]),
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
