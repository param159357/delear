import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show appFlavor;

import '../data/access.dart';
import '../data/app.dart';
import '../data/billing.dart';

/// Offers the paid plan. Closes itself once the plan is active.
class ProPage extends StatefulWidget {
  const ProPage({super.key, required this.app});
  final App app;

  @override
  State<ProPage> createState() => _ProPageState();
}

class _ProPageState extends State<ProPage> {
  Access get _access => widget.app.access;
  late final _changes = Listenable.merge([_access, widget.app.billing]);

  @override
  void initState() {
    super.initState();
    _access.addListener(_check);
    if (widget.app.billing?.products.isEmpty ?? false) widget.app.billing!.refresh();
  }

  @override
  void dispose() {
    _access.removeListener(_check);
    super.dispose();
  }

  void _check() {
    if (_access.pro && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Delear Pro')),
        body: ListenableBuilder(
          listenable: _changes,
          builder: (context, _) {
            final billing = widget.app.billing, products = billing?.products ?? const [];
            final big = Theme.of(context).textTheme;
            return ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 32), children: [
              Text('Design as many properties as you like', style: big.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              Text(
                _access.left == 0
                    ? 'You have used your ${Access.freeHomes} free properties. They stay open, with all their layouts.'
                    : 'You have ${_access.left} of ${Access.freeHomes} free properties left. Each includes all its layouts.',
                style: const TextStyle(height: 1.45),
              ),
              const SizedBox(height: 20),
              for (final t in const ['3D walkthrough of every layout', 'Move walls and furniture', 'PDF plans to share with your client or contractor'])
                ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.check), title: Text(t)),
              const SizedBox(height: 16),
              for (final p in products)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: FilledButton(
                    onPressed: billing!.busy ? null : () => billing.buy(p),
                    child: Text('${p.price} per ${p.id == Billing.yearly ? 'year' : 'month'}'),
                  ),
                ),
              if (products.isEmpty) const Text('Plans are not available right now. Check your connection and that you are signed in to Google Play.'),
              if (billing?.message case final String m)
                Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Semantics(liveRegion: true, child: Text(m, style: const TextStyle(fontWeight: FontWeight.w600)))),
              if (products.isNotEmpty) const Text('Renews automatically until you cancel in Google Play.'),
              TextButton(onPressed: billing?.refresh, child: const Text('I already have a plan')),
              if (kDebugMode && appFlavor == 'dev')
                TextButton(onPressed: () => _access.setPro(true), child: const Text('Unlock for testing (development only)')),
            ]);
          },
        ),
      );
}
