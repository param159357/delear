import 'package:delear/core/generator.dart';
import 'package:delear/core/models.dart';
import 'package:delear/data/app.dart';
import 'package:delear/data/project_store.dart';
import 'package:delear/main.dart';
import 'package:delear/ui/plan_page.dart';
import 'package:delear/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<ProjectStore> openStore() async => (await openApp()).store;
Future<App> openApp() => App.open(services: false);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('from a plot size to ranked layouts and a plan', (tester) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(DelearApp(app: await openApp()));
    await tester.tap(find.text('Design my home'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Create layouts'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Enter the width'), findsOneWidget);

    await tester.enterText(find.byType(TextField).at(0), '30');
    await tester.enterText(find.byType(TextField).at(1), '40');
    await tester.runAsync(() async {
      await tester.tap(find.text('Create layouts'));
      for (var i = 0; i < 100 && find.textContaining('best first').evaluate().isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump(const Duration(milliseconds: 50));
      }
    });
    await tester.pumpAndSettle();
    expect(find.textContaining('best first'), findsOneWidget);
    await tester.tap(find.text('Design 1'));
    await tester.pumpAndSettle();
    expect(find.text('Explore in 3D'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the 2D plan draws', (tester) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final plan = generateLayouts(const Brief(width: 30, depth: 40, floors: 2, bedrooms: 3, bathrooms: 3, parking: true, pooja: true)).plans.first;
    await tester.pumpWidget(MaterialApp(theme: buildTheme(), home: PlanPage(app: await openApp(), plan: plan)));
    await expectLater(find.byType(PlanPage), matchesGoldenFile('goldens/plan.png'));
  });

  test('saved designs come back the same, and damaged ones are kept', () async {
    final plan = generateLayouts(const Brief(width: 40, depth: 50, floors: 2, bedrooms: 4, bathrooms: 4)).plans.first;
    final store = await openStore();
    await store.save(Project(id: 'a', name: 'Home', plan: plan, savedAt: DateTime(2026), style: HomeStyle.luxury));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('project.b', '{broken');
    await prefs.setStringList('projects', ['a', 'b']);

    final again = await openStore();
    expect(again.projects.single.style, HomeStyle.luxury);
    expect(again.projects.single.plan.toJson(), plan.toJson());
    expect(again.unreadable, 1);
    await again.delete('a');
    expect(prefs.getStringList('projects'), ['b']);
    expect(prefs.getString('project.b'), '{broken');
  });

  test('lengths read naturally', () {
    expect(length(12.5, metric: false), "12' 6\"");
    expect(length(10, metric: true), '3.05 m');
  });
}
