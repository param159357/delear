import 'package:flutter/material.dart';

import '../data/project_store.dart';

/// What goes into the PDF.
class ReportParts {
  const ReportParts({this.pictures = false, this.vastu = false, this.wiring = false, this.costs = false, this.firm = '', this.cad = false});
  final bool pictures, vastu, wiring, costs;

  /// A drawing for CAD programs instead of a PDF.
  final bool cad;

  /// Name and phone number of the builder, shown on each page.
  final String firm;
}

Future<ReportParts?> chooseParts(BuildContext context, ProjectStore store, {required bool pictures}) => showModalBottomSheet<ReportParts>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _Parts(store, pictures),
    );

class _Parts extends StatefulWidget {
  const _Parts(this.store, this.pictures);
  final ProjectStore store;
  final bool pictures;

  @override
  State<_Parts> createState() => _PartsState();
}

class _PartsState extends State<_Parts> {
  late final _firm = TextEditingController(text: widget.store.firm);
  late bool _pictures = widget.pictures;
  bool _vastu = true, _wiring = true, _costs = true;

  @override
  void dispose() {
    _firm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget part(String title, String about, bool on, void Function(bool) set) => CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: Text(title),
          subtitle: Text(about),
          value: on,
          onChanged: (v) => setState(() => set(v ?? false)),
        );
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Share the plan', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          const Text('The PDF always has the 2D plan of every floor.'),
          if (widget.pictures) part('Furnished pictures', 'Each floor in 3D', _pictures, (v) => _pictures = v),
          part('Vastu and home check', 'Directions, sizes, light and storage', _vastu, (v) => _vastu = v),
          part('Wiring', 'Lights, fans, sockets and switches', _wiring, (v) => _wiring = v),
          part('Cost and materials', 'Leave this out when you share with a buyer', _costs, (v) => _costs = v),
          const SizedBox(height: 8),
          TextField(
            controller: _firm,
            maxLength: 60,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Your firm and phone number (optional)', helperText: 'Printed at the top of each page'),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () {
              final firm = _firm.text.trim();
              widget.store.setFirm(firm);
              Navigator.pop(context, ReportParts(pictures: _pictures, vastu: _vastu, wiring: _wiring, costs: _costs, firm: firm));
            },
            icon: const Icon(Icons.share_outlined),
            label: const Text('Create and share'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => Navigator.pop(context, const ReportParts(cad: true)),
            icon: const Icon(Icons.architecture),
            label: const Text('CAD file for the architect (DXF)'),
          ),
        ]),
      ),
    );
  }
}
