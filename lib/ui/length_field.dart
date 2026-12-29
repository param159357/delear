import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'theme.dart';

/// Holds a length in feet, however it is typed.
class LengthController extends ChangeNotifier {
  LengthController([this._feet]);
  double? _feet;
  double? get feet => _feet;
  set feet(double? v) {
    _feet = v;
    notifyListeners();
  }
}

/// A box for a length. In feet and inches it has two parts.
class LengthField extends StatefulWidget {
  const LengthField({super.key, required this.controller, required this.label, required this.unit, this.enabled = true});
  final LengthController controller;
  final String label;
  final Unit unit;
  final bool enabled;

  @override
  State<LengthField> createState() => _LengthFieldState();
}

class _LengthFieldState extends State<LengthField> {
  final _main = TextEditingController(), _inches = TextEditingController();

  @override
  void initState() {
    super.initState();
    _write();
  }

  @override
  void didUpdateWidget(LengthField old) {
    super.didUpdateWidget(old);
    // Converts what is already typed.
    if (old.unit != widget.unit || old.controller != widget.controller) _write();
  }

  @override
  void dispose() {
    _main.dispose();
    _inches.dispose();
    super.dispose();
  }

  void _write() {
    final feet = widget.controller.feet;
    if (feet == null) {
      _main.text = _inches.text = '';
    } else if (widget.unit == Unit.ftin) {
      final inches = (feet * 12).round();
      _main.text = '${inches ~/ 12}';
      _inches.text = '${inches % 12}';
    } else {
      _main.text = plain(feet * widget.unit.perFoot, widget.unit == Unit.cm || widget.unit == Unit.inch ? 1 : 2);
    }
  }

  void _read(String _) {
    double? number(TextEditingController c) => double.tryParse(c.text.trim().replaceAll(',', '.'));
    final v = number(_main);
    if (widget.unit == Unit.ftin) {
      final i = number(_inches);
      widget.controller.feet = v == null && i == null ? null : (v ?? 0) + (i ?? 0) / 12;
    } else {
      widget.controller.feet = v == null ? null : widget.unit.toFeet(v);
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget box(TextEditingController c, String? label, String suffix) => TextField(
          controller: c,
          enabled: widget.enabled,
          onChanged: _read,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[0-9.,]')), LengthLimitingTextInputFormatter(8)],
          decoration: InputDecoration(labelText: label, suffixText: suffix),
        );
    if (widget.unit != Unit.ftin) return box(_main, widget.label, widget.unit.short);
    return Row(children: [
      Expanded(flex: 5, child: box(_main, widget.label, 'ft')),
      const SizedBox(width: 6),
      Expanded(flex: 4, child: box(_inches, null, 'in')),
    ]);
  }
}

/// All units side by side, to tap one.
class UnitPicker extends StatelessWidget {
  const UnitPicker({super.key, required this.unit, required this.onChanged});
  final Unit unit;
  final ValueChanged<Unit> onChanged;

  @override
  Widget build(BuildContext context) => Wrap(spacing: 8, runSpacing: 4, children: [
        for (final u in Unit.values) ChoiceChip(label: Text(u.label), selected: u == unit, showCheckmark: false, onSelected: (_) => onChanged(u)),
      ]);
}
