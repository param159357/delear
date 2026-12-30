import 'package:flutter/material.dart';

import '../core/family.dart';
import '../core/models.dart';
import '../data/app.dart';
import 'compare_page.dart';
import 'pictures.dart';
import 'plan_page.dart';
import 'theme.dart';

class ResultsPage extends StatelessWidget {
  const ResultsPage({super.key, required this.app, required this.plans});
  final App app;
  final List<HomePlan> plans;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(plans.length == 1 ? '1 layout' : '${plans.length} layouts, best first'), actions: [
          if (plans.length > 1)
            TextButton.icon(
              onPressed: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => ComparePage(app: app, choices: [for (final (i, p) in plans.indexed) (name: '${i + 1}. ${p.title}', plan: p, style: p.brief.style, id: null)]))),
              icon: const Icon(Icons.compare_arrows),
              label: const Text('Compare'),
            ),
        ]),
        body: PictureStudio(
          app: app,
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
            itemCount: plans.length,
            separatorBuilder: (_, _) => const SizedBox(height: 14),
            itemBuilder: (_, i) => _Layout(app, plans[i]),
          ),
        ),
      );
}

class _Layout extends StatefulWidget {
  const _Layout(this.app, this.plan);
  final App app;
  final HomePlan plan;

  @override
  State<_Layout> createState() => _LayoutState();
}

class _LayoutState extends State<_Layout> with AutomaticKeepAliveClientMixin {
  int _level = 0;

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final p = widget.plan, big = Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800);
    return Card(
      child: InkWell(
        onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => PlanPage(app: widget.app, plan: p))),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            LayoutBuilder(
              builder: (_, box) => SizedBox(
                width: double.infinity,
                height: (box.maxWidth * Pictures.shapeOf(p.floors[_level])).clamp(180, 440),
                child: FloorView(app: widget.app, plan: p, level: _level, style: p.brief.style),
              ),
            ),
            if (p.floors.length > 1)
              Center(child: Padding(padding: const EdgeInsets.only(top: 10), child: FloorPicker(count: p.floors.length, level: _level, onChanged: (v) => setState(() => _level = v)))),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: Text(p.title, style: big)),
              Text('${p.score.total}/100', style: big),
            ]),
            Text('${areaText(p.builtArea, unit: widget.app.store.unit)} built'),
            const SizedBox(height: 10),
            Highlights(p),
          ]),
        ),
      ),
    );
  }
}

/// What families would like about a home.
class Highlights extends StatelessWidget {
  const Highlights(this.plan, {super.key, this.count = 3});
  final HomePlan plan;
  final int count;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final h in highlights(plan).take(count))
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Padding(padding: EdgeInsets.only(top: 1), child: Icon(Icons.check, size: 18, color: Color(0xFF2E7D5B))),
              const SizedBox(width: 8),
              Expanded(child: Text(h)),
            ]),
          ),
      ]);
}

class ScoreBars extends StatelessWidget {
  const ScoreBars(this.plan, {super.key});
  final HomePlan plan;

  @override
  Widget build(BuildContext context) {
    final s = plan.score;
    return Column(children: [
      for (final (label, v) in [('Room sizes', s.space), ('Daylight', s.light), ('Family living', s.flow), if (plan.brief.vastu) ('Vastu', s.vastu)])
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: MergeSemantics(
            child: Row(children: [
              SizedBox(width: 120, child: Text(label)),
              Expanded(
                child: ExcludeSemantics(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(value: v / 100, minHeight: 8, color: sun, backgroundColor: paper),
                  ),
                ),
              ),
              SizedBox(width: 36, child: Text('$v', textAlign: TextAlign.end, style: const TextStyle(fontWeight: FontWeight.w700))),
            ]),
          ),
        ),
    ]);
  }
}
