import 'package:flutter/material.dart';

import '../data/app.dart';
import '../data/project_store.dart';
import 'account_page.dart';
import 'brief_page.dart';
import 'plan_page.dart';
import 'plan_painter.dart';
import 'theme.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key, required this.app});
  final App app;

  void _new(BuildContext context) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => BriefPage(app: app)));

  Future<void> _delete(BuildContext context, Project p) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Delete "${p.name}"?'),
        content: Text(app.cloud?.signedIn ?? false
            ? 'This removes the design from this phone and your backup. It cannot be undone.'
            : 'This removes the design from this phone. It cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete')),
        ],
      ),
    );
    if (yes ?? false) await app.store.delete(p.id);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: app.store,
        builder: (context, _) {
          final items = app.store.projects;
          return Scaffold(
            appBar: AppBar(title: const Text('My designs'), actions: [
              IconButton(
                tooltip: 'Account and plan',
                icon: const Icon(Icons.account_circle_outlined),
                onPressed: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => AccountPage(app: app))),
              ),
            ]),
            floatingActionButton: items.isEmpty
                ? null
                : FloatingActionButton.extended(onPressed: () => _new(context), icon: const Icon(Icons.add), label: const Text('New design')),
            body: items.isEmpty
                ? _Empty(onStart: () => _new(context))
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (context, i) {
                      final p = items[i], b = p.plan.brief;
                      return Card(
                        child: InkWell(
                          onTap: () => Navigator.push(context,
                              MaterialPageRoute<void>(builder: (_) => PlanPage(app: app, plan: p.plan, projectId: p.id))),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Row(children: [
                              SizedBox(width: 84, height: 100, child: CustomPaint(painter: PlanPainter(p.plan, 0, detailed: false))),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text(p.name, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                                  const SizedBox(height: 4),
                                  Text('${length(b.width, metric: app.store.metric)} × ${length(b.depth, metric: app.store.metric)}, ${b.bedrooms} BHK'
                                      '${b.floors > 1 ? ', ${b.floors} floors' : ''}'),
                                ]),
                              ),
                              IconButton(tooltip: 'Delete ${p.name}', onPressed: () => _delete(context, p), icon: const Icon(Icons.delete_outline)),
                            ]),
                          ),
                        ),
                      );
                    },
                  ),
          );
        },
      );
}

/// The opening screen: pictures taken in the app's own 3D view.
class _Empty extends StatefulWidget {
  const _Empty({required this.onStart});
  final VoidCallback onStart;

  @override
  State<_Empty> createState() => _EmptyState();
}

class _EmptyState extends State<_Empty> {
  static const _pictures = {
    'classic': 'Two-floor brick house with a clay-tile roof',
    'living': 'Furnished living and dining room',
    'modern': 'Modern two-floor house with a framed balcony',
  };
  int _page = 0;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: Stack(alignment: Alignment.bottomCenter, children: [
                PageView(
                  onPageChanged: (i) => setState(() => _page = i),
                  children: [
                    for (final p in _pictures.entries)
                      Image.asset('assets/images/${p.key}.webp', fit: BoxFit.cover, height: double.infinity, semanticLabel: p.value),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    for (var i = 0; i < _pictures.length; i++)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        width: i == _page ? 22 : 8,
                        height: 8,
                        decoration: BoxDecoration(color: i == _page ? sun : Colors.white, borderRadius: BorderRadius.circular(4)),
                      ),
                  ]),
                ),
              ]),
            ),
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 22, 24, 20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('Walk through your home before it is built',
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800, height: 1.15)),
              const SizedBox(height: 10),
              const Text('Enter the size of your plot or flat. You get furnished layouts to compare in 2D and explore in 3D.',
                  style: TextStyle(fontSize: 16, height: 1.45)),
              const SizedBox(height: 20),
              FilledButton(onPressed: widget.onStart, child: const Text('Design my home')),
            ]),
          ),
        ),
      ]);
}
