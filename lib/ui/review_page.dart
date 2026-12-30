import 'package:flutter/material.dart';

import '../core/checks.dart';
import '../core/electrical.dart';
import '../core/models.dart';
import '../core/quantities.dart';
import '../core/vastu.dart';
import '../data/app.dart';
import 'overlays.dart';
import 'plan_page.dart';
import 'plan_painter.dart';

const wiringNote = 'A first plan to talk over with your electrician, who decides the final points, wires and safety switches.';
const materialNote = 'For planning only. Your engineer\'s drawings decide the real amounts, and local practice changes them.';
const vastuNote = 'Traditional guidance, not a building rule. Experts differ on some points.';

/// Vastu, home check, wiring and materials of one design. Pops with a new plan
/// when the owner takes a suggested change.
class ReviewPage extends StatefulWidget {
  const ReviewPage({super.key, required this.app, required this.plan, this.tab = 0, this.level = 0});
  final App app;
  final HomePlan plan;
  final int tab, level;

  @override
  State<ReviewPage> createState() => _ReviewPageState();
}

class _ReviewPageState extends State<ReviewPage> {
  late int _level = widget.level;
  late HomePlan _plan = widget.plan;
  late List<VastuNote> _notes;
  late List<VastuFix> _fixes;
  late List<Check> _checks;

  @override
  void initState() {
    super.initState();
    _work();
  }

  void _work() {
    _notes = vastuNotes(_plan);
    _fixes = vastuFixes(_plan);
    _checks = homeChecks(_plan);
  }

  void _use(HomePlan p, String text) {
    final before = _plan;
    void set(HomePlan to) {
      if (mounted) {
        setState(() {
          _plan = to;
          _work();
        });
      }
    }

    set(p);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('Done: $text'), action: SnackBarAction(label: 'Undo', onPressed: () => set(before))));
  }

  Widget _drawing(CustomPainter over, {bool named = true}) => Column(children: [
        if (_plan.floors.length > 1) Padding(padding: const EdgeInsets.only(bottom: 8), child: FloorPicker(count: _plan.floors.length, level: _level, onChanged: (v) => setState(() => _level = v))),
        LayoutBuilder(
          builder: (_, box) => SizedBox(
            height: (box.maxWidth * _plan.brief.depth / _plan.brief.width + 50).clamp(220, 520),
            child: InteractiveViewer(
              maxScale: 6,
              child: CustomPaint(size: Size.infinite, painter: PlanPainter(_plan, _level, named: named, unit: widget.app.store.unit), foregroundPainter: over),
            ),
          ),
        ),
      ]);

  Widget _list(List<Widget> children) => ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: children);

  Widget _heading(String text) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 8),
        child: Text(text, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
      );

  @override
  Widget build(BuildContext context) {
    final big = Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _plan);
      },
      child: DefaultTabController(
        length: 4,
        initialIndex: widget.tab,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('Home report'),
            bottom: const TabBar(isScrollable: true, tabAlignment: TabAlignment.start, tabs: [Tab(text: 'Home check'), Tab(text: 'Vastu'), Tab(text: 'Wiring'), Tab(text: 'Materials')]),
          ),
          body: TabBarView(physics: const NeverScrollableScrollPhysics(), children: [_check(big), _vastu(big), _wiring(big), _materials(big)]),
        ),
      ),
    );
  }

  Widget _check(TextStyle? big) {
    final wrong = [for (final c in _checks) if (!c.ok) c], right = [for (final c in _checks) if (c.ok) c];
    return _list([
      Text(wrong.isEmpty ? 'Nothing to fix' : '${wrong.length} ${wrong.length == 1 ? 'thing' : 'things'} to look at', style: big),
      const SizedBox(height: 12),
      for (final c in [...wrong, ...right])
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Card(
            child: ListTile(
              leading: Icon(c.ok ? Icons.check_circle : Icons.error_outline, color: c.ok ? good : fair, semanticLabel: c.ok ? 'Good' : 'Look at this'),
              title: Text(c.title, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: c.detail.isEmpty ? null : Text(c.detail),
            ),
          ),
        ),
      const SizedBox(height: 8),
      const Text('Sizes follow common Indian building rules. Your city can ask for more, so check with your architect.'),
    ]);
  }

  Widget _vastu(TextStyle? big) => _list([
        Text('${vastuScore(_plan)}/100', style: big),
        const SizedBox(height: 4),
        const Text(vastuNote),
        const SizedBox(height: 12),
        _drawing(VastuPainter(_plan, _level, _notes)),
        if (_fixes.isNotEmpty) _heading('Changes that help'),
        for (final f in _fixes)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Card(
              child: ListTile(
                title: Text(f.text, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text('Brings Vastu to ${vastuScore(f.plan)}/100'),
                trailing: FilledButton(style: FilledButton.styleFrom(minimumSize: const Size(56, 44)), onPressed: () => _use(f.plan, f.text), child: const Text('Use')),
              ),
            ),
          ),
        _heading('Room by room'),
        for (final n in [..._notes]..sort((a, b) => b.verdict.index.compareTo(a.verdict.index)))
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Card(
              child: ListTile(
                title: Text(
                  '${n.what}${_plan.floors.length > 1 && n.room != null ? ' (${n.level == 0 ? 'ground' : 'floor ${n.level}'})' : ''}: ${n.zone.toLowerCase()}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: n.verdict == Verdict.good ? null : Text(n.why),
                trailing: Text(switch (n.verdict) { Verdict.good => 'Good', Verdict.fair => 'Okay', Verdict.poor => 'Avoid' },
                    style: TextStyle(color: verdictColour(n.verdict), fontWeight: FontWeight.w800, fontSize: 14)),
              ),
            ),
          ),
      ]);

  Widget _wiring(TextStyle? big) {
    final all = [for (final f in _plan.floors) ...electricalPoints(f)], load = connectedLoad(_plan);
    return _list([
      Text('${all.length} points', style: big),
      const SizedBox(height: 4),
      Text('Placed around your furniture. Likely load: about ${load.ceil()} kW.'),
      const SizedBox(height: 12),
      _drawing(WiringPainter(_plan, _level), named: false),
      _heading('How many of each'),
      Card(
        child: Column(children: [
          for (final e in pointCounts(all).entries)
            ListTile(
              dense: true,
              leading: SizedBox(width: 26, height: 26, child: CustomPaint(painter: MarkPainter(e.key))),
              title: Text(e.key.label),
              trailing: Text('${e.value}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            ),
        ]),
      ),
      const SizedBox(height: 12),
      const Text(wiringNote),
    ]);
  }

  Widget _materials(TextStyle? big) => _list([
        Text('What to buy', style: big),
        const SizedBox(height: 12),
        Card(
          child: Column(children: [
            for (final m in materials(_plan))
              ListTile(
                title: Text(m.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(m.about),
                trailing: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 150),
                  child: Text(m.amount, textAlign: TextAlign.end, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 12),
        const Text(materialNote),
      ]);
}
