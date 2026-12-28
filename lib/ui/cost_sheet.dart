import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/cost.dart';
import '../core/models.dart';
import 'theme.dart';

/// The one-line estimate on the plan page. Opens the details.
class CostBar extends StatelessWidget {
  const CostBar({super.key, required this.plan, required this.metric});
  final HomePlan plan;
  final bool metric;

  @override
  Widget build(BuildContext context) {
    final e = Estimate.of(plan, Finish.standard.rate(plan.brief));
    return Card(
      child: ListTile(
        leading: const Icon(Icons.currency_rupee, color: ink),
        title: Text('${rupees(e.low)} to ${rupees(e.high)}', style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(plan.brief.isFlat ? 'Rough cost of full interiors' : 'Rough cost to build, standard finish'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => showModalBottomSheet<void>(
          context: context,
          showDragHandle: true,
          isScrollControlled: true,
          builder: (_) => CostSheet(plan: plan, metric: metric),
        ),
      ),
    );
  }
}

class CostSheet extends StatefulWidget {
  const CostSheet({super.key, required this.plan, required this.metric});
  final HomePlan plan;
  final bool metric;

  @override
  State<CostSheet> createState() => _CostSheetState();
}

class _CostSheetState extends State<CostSheet> {
  Finish? _finish = Finish.standard;
  late final _rate = TextEditingController(text: '${Finish.standard.rate(widget.plan.brief)}');

  @override
  void dispose() {
    _rate.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.plan.brief, t = Theme.of(context).textTheme;
    final rate = int.tryParse(_rate.text) ?? 0, e = Estimate.of(widget.plan, rate);
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(b.isFlat ? 'Cost of interiors' : 'Cost to build', style: t.titleMedium),
          const SizedBox(height: 4),
          Text(rate > 0 ? '${rupees(e.low)} to ${rupees(e.high)}' : 'Enter a rate', style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text('${areaText(e.area, metric: widget.metric)} built area'),
          const SizedBox(height: 16),
          SegmentedButton<Finish>(
            showSelectedIcon: false,
            emptySelectionAllowed: true,
            segments: [for (final f in Finish.values) ButtonSegment(value: f, label: Text(f.label))],
            selected: {?_finish},
            onSelectionChanged: (v) => setState(() {
              _finish = v.firstOrNull ?? _finish;
              if (_finish != null) _rate.text = '${_finish!.rate(b)}';
            }),
          ),
          const SizedBox(height: 8),
          Text(_finish?.about ?? 'Your own rate'),
          const SizedBox(height: 16),
          TextField(
            controller: _rate,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(5)],
            decoration: const InputDecoration(labelText: 'Rate in your city', prefixText: '₹ ', suffixText: 'per sq ft'),
            onChanged: (_) => setState(() => _finish = null),
          ),
          if (!b.isFlat && rate > 0) ...[
            const SizedBox(height: 16),
            for (final s in houseShares.entries)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(children: [Expanded(child: Text(s.key)), Text(rupees(e.total * s.value), style: const TextStyle(fontWeight: FontWeight.w700))]),
              ),
          ],
          const SizedBox(height: 14),
          Text(b.isFlat
              ? 'For planning only. Based on typical 2026 interior rates in India. Get a written quote before you decide.'
              : 'For planning only. Based on typical 2026 rates in India. Land, approvals, boundary wall and furniture are extra. Get a written quote before you decide.'),
        ]),
      ),
    );
  }
}
