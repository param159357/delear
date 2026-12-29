import 'package:flutter/material.dart';

import '../data/app.dart';
import '../data/project_store.dart';
import 'account_page.dart';
import 'brief_page.dart';
import 'plan_page.dart';
import 'pictures.dart';
import 'scratch_page.dart';
import 'theme.dart';
import 'welcome.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key, required this.app});
  final App app;

  void _open(BuildContext context, Widget page) => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));

  Future<void> _new(BuildContext context) async {
    final own = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.auto_awesome_mosaic_outlined, color: ink),
            title: const Text('Get layouts for my size', style: TextStyle(fontWeight: FontWeight.w700)),
            subtitle: const Text('Compare ready plans, then change what you like'),
            onTap: () => Navigator.pop(c, false),
          ),
          ListTile(
            leading: const Icon(Icons.architecture, color: ink),
            title: const Text('Build it myself', style: TextStyle(fontWeight: FontWeight.w700)),
            subtitle: const Text('Start from an empty plot and place everything'),
            onTap: () => Navigator.pop(c, true),
          ),
          const SizedBox(height: 12),
        ]),
      ),
    );
    if (own != null && context.mounted) _open(context, own ? ScratchPage(app: app) : BriefPage(app: app));
  }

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
          if (items.isEmpty) {
            return WelcomePage(
              onStart: () => _open(context, BriefPage(app: app)),
              onOwn: () => _open(context, ScratchPage(app: app)),
              onAccount: () => _open(context, AccountPage(app: app)),
            );
          }
          return Scaffold(
            appBar: AppBar(title: const Text('My designs'), actions: [
              IconButton(
                tooltip: 'Account and plan',
                icon: const Icon(Icons.account_circle_outlined),
                onPressed: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => AccountPage(app: app))),
              ),
            ]),
            floatingActionButton: FloatingActionButton.extended(onPressed: () => _new(context), icon: const Icon(Icons.add), label: const Text('New design')),
            body: PictureStudio(
              app: app,
              child: ListView.separated(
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
                              SizedBox(width: 104, height: 112, child: FloorView(app: app, plan: p.plan, level: 0, style: p.style, labels: false)),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text(p.name, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                                  const SizedBox(height: 4),
                                  Text('${length(b.width, unit: app.store.unit)} × ${length(b.depth, unit: app.store.unit)}, ${b.bedrooms == 0 ? 'own design' : '${b.bedrooms} BHK'}'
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
            ),
          );
        },
      );
}
