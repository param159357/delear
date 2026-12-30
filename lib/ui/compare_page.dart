import 'package:flutter/material.dart';

import '../core/checks.dart';
import '../core/cost.dart';
import '../core/models.dart';
import '../core/vastu.dart';
import '../data/app.dart';
import 'pictures.dart';
import 'plan_page.dart';
import 'theme.dart';

/// One home to compare. [id] is set for saved designs.
typedef Choice = ({String name, HomePlan plan, HomeStyle style, String? id});

/// Two homes side by side.
class ComparePage extends StatefulWidget {
  const ComparePage({super.key, required this.app, required this.choices});
  final App app;
  final List<Choice> choices;

  @override
  State<ComparePage> createState() => _ComparePageState();
}

class _ComparePageState extends State<ComparePage> {
  final _at = [0, 1];

  @override
  Widget build(BuildContext context) {
    final unit = widget.app.store.unit, two = [for (final i in _at) widget.choices[i]];
    String rooms(HomePlan p, bool Function(Room) test, {bool biggest = false}) {
      final all = [for (final f in p.floors) for (final r in f.rooms) if (test(r)) r]..sort((a, b) => b.area.compareTo(a.area));
      if (all.isEmpty) return 'None';
      return [for (final r in biggest ? all.take(1) : all) '${length(r.w - .5, unit: unit)} × ${length(r.d - .5, unit: unit)}'].join('\n');
    }

    int count(HomePlan p, RoomType t) => [for (final f in p.floors) ...f.rooms.where((r) => r.type == t)].length;
    final rows = <(String, String Function(HomePlan), num Function(HomePlan)?)>[
      ('Score', (p) => '${p.score.total}/100', (p) => p.score.total),
      ('Vastu', (p) => '${vastuScore(p)}/100', vastuScore),
      ('To look at in the home check', (p) => '${homeChecks(p).where((c) => !c.ok).length}', (p) => -homeChecks(p).where((c) => !c.ok).length),
      ('Built area', (p) => areaText(p.builtArea, unit: unit), null),
      ('Rough cost, standard finish', (p) {
        final e = Estimate.of(p, Finish.standard.rate(p.brief));
        return '${rupees(e.low)} to ${rupees(e.high)}';
      }, null),
      ('Bedrooms and bathrooms', (p) => '${count(p, RoomType.bedroom)} and ${count(p, RoomType.bath)}', null),
      ('Living room', (p) => rooms(p, (r) => r.type == RoomType.living, biggest: true), null),
      ('Kitchen', (p) => rooms(p, (r) => r.type == RoomType.kitchen, biggest: true), null),
      ('Bedrooms', (p) => rooms(p, (r) => r.type == RoomType.bedroom), null),
      ('Pooja room', (p) => rooms(p, (r) => r.type == RoomType.pooja, biggest: true), null),
      ('Balcony', (p) => rooms(p, (r) => r.type == RoomType.balcony), null),
    ];
    Widget pair(Widget Function(int) make) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: make(0)), const SizedBox(width: 12), Expanded(child: make(1))]);
    return Scaffold(
      appBar: AppBar(title: const Text('Compare')),
      body: PictureStudio(
        app: widget.app,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
          pair((k) => DropdownButtonFormField<int>(
                initialValue: _at[k],
                isExpanded: true,
                decoration: InputDecoration(labelText: k == 0 ? 'First' : 'Second'),
                items: [for (final (i, c) in widget.choices.indexed) DropdownMenuItem(value: i, child: Text(c.name, overflow: TextOverflow.ellipsis))],
                onChanged: (v) => setState(() => _at[k] = v ?? _at[k]),
              )),
          const SizedBox(height: 12),
          pair((k) => SizedBox(height: 210, child: FloorView(app: widget.app, plan: two[k].plan, level: 0, style: two[k].style, labels: false))),
          const SizedBox(height: 8),
          for (final (label, text, worth) in rows)
            () {
              final better = worth == null ? null : worth(two[0].plan).compareTo(worth(two[1].plan));
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(label),
                      const SizedBox(height: 4),
                      pair((k) => Text(text(two[k].plan),
                          style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: better != null && better != 0 && (better > 0) == (k == 0) ? const Color(0xFF2E7D5B) : ink))),
                    ]),
                  ),
                ),
              );
            }(),
          const SizedBox(height: 8),
          pair((k) => FilledButton(
                onPressed: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => PlanPage(app: widget.app, plan: two[k].plan, projectId: two[k].id))),
                child: Text(k == 0 ? 'Open first' : 'Open second'),
              )),
        ]),
      ),
    );
  }
}
