import 'package:flutter/material.dart';

import '../core/models.dart';
import '../data/app.dart';
import 'plan_page.dart';
import 'plan_painter.dart';
import 'theme.dart';

class ResultsPage extends StatelessWidget {
  const ResultsPage({super.key, required this.app, required this.plans});
  final App app;
  final List<HomePlan> plans;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(plans.length == 1 ? '1 layout' : '${plans.length} layouts, best first')),
        body: ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          itemCount: plans.length,
          separatorBuilder: (_, _) => const SizedBox(height: 14),
          itemBuilder: (context, i) {
            final p = plans[i];
            return Card(
              child: InkWell(
                onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => PlanPage(app: app, plan: p))),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    SizedBox(
                      height: 200,
                      child: Row(children: [
                        for (var f = 0; f < p.floors.length; f++)
                          Expanded(child: CustomPaint(size: Size.infinite, painter: PlanPainter(p, f, detailed: false))),
                      ]),
                    ),
                    const SizedBox(height: 12),
                    Row(children: [
                      Expanded(child: Text(p.title, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800))),
                      Text('${p.score.total}/100', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                    ]),
                    Text('${areaText(p.builtArea, metric: app.store.metric)} built'),
                    const SizedBox(height: 10),
                    ScoreBars(p),
                  ]),
                ),
              ),
            );
          },
        ),
      );
}

class ScoreBars extends StatelessWidget {
  const ScoreBars(this.plan, {super.key});
  final HomePlan plan;

  @override
  Widget build(BuildContext context) {
    final s = plan.score;
    return Column(children: [
      for (final (label, v) in [('Room sizes', s.space), ('Daylight', s.light), ('Little wasted space', s.flow), if (plan.brief.vastu) ('Vastu', s.vastu)])
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: MergeSemantics(
            child: Row(children: [
              SizedBox(width: 140, child: Text(label)),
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
