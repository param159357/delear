import 'package:flutter/material.dart';

import '../core/design.dart';
import '../core/models.dart';
import '../data/app.dart';
import 'compass.dart';
import 'edit_page.dart';
import 'length_field.dart';
import 'plan_page.dart';
import 'pro_page.dart';
import 'theme.dart';

/// Starts an own design: the size first, then an empty plot to build on.
class ScratchPage extends StatefulWidget {
  const ScratchPage({super.key, required this.app});
  final App app;

  @override
  State<ScratchPage> createState() => _ScratchPageState();
}

class _ScratchPageState extends State<ScratchPage> {
  final _width = LengthController(), _depth = LengthController();
  late Unit _unit = widget.app.store.unit;
  PropertyKind _kind = PropertyKind.house;
  Facing _facing = Facing.east;
  String? _error;

  @override
  void dispose() {
    _width.dispose();
    _depth.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    FocusScope.of(context).unfocus();
    final w = _width.feet, d = _depth.feet;
    final problem = w == null || d == null
        ? 'Enter the width and depth of your property.'
        : w < 8 || d < 8 || w > 200 || d > 200
            ? 'Each side can be from ${length(8, unit: _unit)} to ${length(200, unit: _unit)}.'
            : null;
    setState(() => _error = problem);
    if (problem != null) return;
    final brief = Brief(width: exact(w!), depth: exact(d!), kind: _kind, bedrooms: 0, bathrooms: 0, facing: _facing), access = widget.app.access;
    if (!await access.open(brief)) {
      if (!mounted) return;
      await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => ProPage(app: widget.app)));
      if (!await access.open(brief)) return;
    }
    if (!mounted) return;
    final plan = await Navigator.push(context, MaterialPageRoute<HomePlan>(builder: (_) => EditPage(app: widget.app, plan: emptyPlan(brief), level: 0)));
    if (plan == null || !mounted) return;
    // Hours of work can go into this, so it is saved without asking.
    await Navigator.pushReplacement(context, MaterialPageRoute<void>(builder: (_) => PlanPage(app: widget.app, plan: plan, keep: true)));
  }

  @override
  Widget build(BuildContext context) {
    final flat = _kind == PropertyKind.flat;
    const head = TextStyle(fontWeight: FontWeight.w700, fontSize: 16);
    return Scaffold(
      appBar: AppBar(title: const Text('Build it myself')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
        const Text('Enter the size, then place every room, wall, door, window and piece of furniture yourself.', style: TextStyle(fontSize: 16, height: 1.45)),
        const SizedBox(height: 20),
        LengthField(controller: _width, label: 'Width', unit: _unit),
        const SizedBox(height: 12),
        LengthField(controller: _depth, label: 'Depth', unit: _unit),
        const SizedBox(height: 12),
        UnitPicker(
          unit: _unit,
          onChanged: (u) {
            setState(() => _unit = u);
            widget.app.store.setUnit(u);
          },
        ),
        const SizedBox(height: 24),
        SegmentedButton<PropertyKind>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: PropertyKind.house, label: Text('House on a plot')),
            ButtonSegment(value: PropertyKind.flat, label: Text('Flat')),
          ],
          selected: {_kind},
          onSelectionChanged: (v) => setState(() => _kind = v.first),
        ),
        const SizedBox(height: 24),
        Text(flat ? 'Balcony side faces' : 'Road side faces', style: head),
        const SizedBox(height: 10),
        CompassPicker(facing: _facing, onChanged: (f) => setState(() => _facing = f)),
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
            FilledButton(onPressed: _start, child: const Text('Start designing')),
          ]),
        ),
      ),
    );
  }
}
