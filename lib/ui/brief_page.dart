import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/generator.dart';
import '../core/models.dart';
import '../data/app.dart';
import 'results_page.dart';

class BriefPage extends StatefulWidget {
  const BriefPage({super.key, required this.app});
  final App app;

  @override
  State<BriefPage> createState() => _BriefPageState();
}

class _BriefPageState extends State<BriefPage> {
  final _width = TextEditingController(), _depth = TextEditingController();
  final _front = TextEditingController(text: '0'), _back = TextEditingController(text: '0'), _sides = TextEditingController(text: '0');
  late bool _metric = widget.app.store.metric;
  PropertyKind _kind = PropertyKind.house;
  Facing _facing = Facing.east;
  HomeStyle _style = HomeStyle.modern;
  int _floors = 1, _beds = 2, _baths = 2;
  bool _parking = true, _pooja = false, _vastu = true, _busy = false, _left = false, _right = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_width, _depth, _front, _back, _sides]) {
      c.dispose();
    }
    super.dispose();
  }

  double? _feet(TextEditingController c) {
    final v = double.tryParse(c.text.trim().replaceAll(',', '.'));
    return v == null ? null : (_metric ? v / 0.3048 : v);
  }

  void _setUnit(bool metric) {
    if (metric == _metric) return;
    // Convert what is already typed.
    for (final c in [_width, _depth, _front, _back, _sides]) {
      final feet = _feet(c);
      if (feet == null) continue;
      c.text = (metric ? feet * 0.3048 : feet).toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
    }
    setState(() => _metric = metric);
    widget.app.store.setMetric(metric);
  }

  void _limitBaths() => _baths = _baths.clamp(_floors, _beds + _floors);

  Future<void> _create([Brief? given]) async {
    FocusScope.of(context).unfocus();
    final w = _feet(_width), d = _feet(_depth);
    if (given == null && (w == null || d == null)) {
      setState(() => _error = 'Enter the width and depth of your property.');
      return;
    }
    final flat = _kind == PropertyKind.flat;
    final brief = given ??
        Brief(
          width: w!, depth: d!, kind: _kind, floors: flat ? 1 : _floors, bedrooms: _beds, bathrooms: _baths,
          parking: !flat && _parking, pooja: _pooja, vastu: _vastu, facing: _facing, style: _style,
          openFront: flat ? 0 : _feet(_front) ?? 0, openBack: flat ? 0 : _feet(_back) ?? 0, openSides: flat ? 0 : _feet(_sides) ?? 0,
          sharedLeft: _left, sharedRight: _right,
        );
    setState(() {
      _busy = true;
      _error = null;
    });
    LayoutResult result;
    try {
      result = await compute(generateLayouts, brief);
    } catch (e) {
      debugPrint('Layout failed: $e');
      result = const LayoutResult([], problem: 'Something went wrong while planning. Please try again.');
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (result.plans.isNotEmpty) {
      await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => ResultsPage(app: widget.app, plans: result.plans)));
      return;
    }
    final s = result.suggestion;
    if (s == null) {
      setState(() => _error = result.problem);
      return;
    }
    final change = [
      if (s.floors != brief.floors) '${s.floors} floors',
      if (s.bedrooms != brief.bedrooms) '${s.bedrooms} bedroom${s.bedrooms == 1 ? '' : 's'}',
      if (s.bathrooms != brief.bathrooms) '${s.bathrooms} bathroom${s.bathrooms == 1 ? '' : 's'}',
      if (s.parking != brief.parking) 'no parking',
    ].join(', ');
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('A tight fit'),
        content: Text('${result.problem} It works with $change.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Change it myself')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Use this')),
        ],
      ),
    );
    if ((yes ?? false) && mounted) await _create(s);
  }

  @override
  Widget build(BuildContext context) {
    final flat = _kind == PropertyKind.flat, unit = _metric ? 'm' : 'ft';
    Widget size(TextEditingController c, String label) => Expanded(
          child: TextField(
            controller: c,
            enabled: !_busy,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[0-9.,]')), LengthLimitingTextInputFormatter(7)],
            decoration: InputDecoration(labelText: label, suffixText: unit),
          ),
        );
    const gap = SizedBox(width: 12, height: 12);

    return Scaffold(
      appBar: AppBar(title: const Text('Your property')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
        SegmentedButton<PropertyKind>(
          segments: const [
            ButtonSegment(value: PropertyKind.house, label: Text('House on a plot'), icon: Icon(Icons.home_outlined)),
            ButtonSegment(value: PropertyKind.flat, label: Text('Flat'), icon: Icon(Icons.apartment)),
          ],
          selected: {_kind},
          onSelectionChanged: (v) => setState(() => _kind = v.first),
        ),
        _Heading(flat ? 'Flat size' : 'Plot size',
            trailing: SegmentedButton<bool>(
              showSelectedIcon: false,
              style: const ButtonStyle(visualDensity: VisualDensity.compact),
              segments: const [ButtonSegment(value: false, label: Text('Feet')), ButtonSegment(value: true, label: Text('Metres'))],
              selected: {_metric},
              onSelectionChanged: (v) => _setUnit(v.first),
            )),
        Row(children: [size(_width, flat ? 'Width' : 'Width along road'), gap, size(_depth, 'Depth')]),
        if (!flat) ...[
          const _Heading('Open space around the house'),
          Row(children: [size(_front, 'Front'), gap, size(_back, 'Back'), gap, size(_sides, 'Each side')]),
          const Padding(padding: EdgeInsets.only(top: 6), child: Text('Local building rules often require some. Check with your authority.')),
        ],
        const _Heading('Neighbours touching your walls'),
        Wrap(spacing: 8, runSpacing: 4, children: [
          FilterChip(label: const Text('Left side'), selected: _left, onSelected: (v) => setState(() => _left = v)),
          FilterChip(label: const Text('Right side'), selected: _right, onSelected: (v) => setState(() => _right = v)),
        ]),
        Padding(padding: const EdgeInsets.only(top: 6), child: Text('Left and right as drawn, with the ${flat ? 'balcony' : 'road'} at the bottom. A shared wall gets no windows.')),
        _Heading(flat ? 'Balcony side faces' : 'Road side faces'),
        Wrap(spacing: 8, runSpacing: 4, children: [
          for (final f in Facing.values)
            ChoiceChip(label: Text(f.label), selected: _facing == f, onSelected: (_) => setState(() => _facing = f)),
        ]),
        const _Heading('Rooms'),
        Card(
          child: Column(children: [
            if (!flat)
              _Stepper('Floors', _floors, 1, 3, (v) => setState(() {
                    _floors = v;
                    if (_beds < v - 1) _beds = v - 1;
                    _limitBaths();
                  })),
            _Stepper('Bedrooms', _beds, flat || _floors == 1 ? 1 : _floors - 1, 8, (v) => setState(() {
                  _beds = v;
                  _limitBaths();
                })),
            _Stepper('Bathrooms', _baths, flat ? 1 : _floors, _beds + (flat ? 1 : _floors), (v) => setState(() => _baths = v)),
            if (!flat) SwitchListTile(title: const Text('Car parking'), value: _parking, onChanged: (v) => setState(() => _parking = v)),
            SwitchListTile(title: const Text('Pooja room'), value: _pooja, onChanged: (v) => setState(() => _pooja = v)),
            SwitchListTile(
                title: const Text('Follow Vastu'), subtitle: const Text('Ranks layouts by common Vastu directions'),
                value: _vastu, onChanged: (v) => setState(() => _vastu = v)),
          ]),
        ),
        const _Heading('Interior style'),
        Wrap(spacing: 8, runSpacing: 4, children: [
          for (final s in HomeStyle.values)
            ChoiceChip(label: Text(s.label), selected: _style == s, onSelected: (_) => setState(() => _style = s)),
        ]),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Semantics(liveRegion: true, child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error, fontWeight: FontWeight.w600))),
              ),
            FilledButton(
              onPressed: _busy ? null : _create,
              child: Text(_busy ? 'Planning your home…' : 'Create layouts'),
            ),
          ]),
        ),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text, {this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 24, bottom: 10),
        child: Row(children: [
          Expanded(child: Text(text, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700))),
          ?trailing,
        ]),
      );
}

class _Stepper extends StatelessWidget {
  const _Stepper(this.label, this.value, this.min, this.max, this.onChanged);
  final String label;
  final int value, min, max;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => ListTile(
        title: Text(label),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          IconButton(tooltip: 'Fewer $label', onPressed: value > min ? () => onChanged(value - 1) : null, icon: const Icon(Icons.remove_circle_outline)),
          SizedBox(width: 28, child: Text('$value', textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700))),
          IconButton(tooltip: 'More $label', onPressed: value < max ? () => onChanged(value + 1) : null, icon: const Icon(Icons.add_circle_outline)),
        ]),
      );
}
