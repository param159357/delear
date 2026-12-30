import 'package:delear/core/generator.dart';
import 'package:delear/data/app.dart';
import 'package:delear/ui/brief_page.dart';
import 'package:delear/ui/plan_painter.dart';
import 'package:delear/ui/plot_field.dart';
import 'package:delear/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'shapes_test.dart' show shapes;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> show(WidgetTester t) async {
    t.view.physicalSize = const Size(1080, 2280);
    t.view.devicePixelRatio = 2.75;
    addTearDown(t.view.reset);
    final app = await App.open(services: false);
    await t.pumpWidget(MaterialApp(theme: buildTheme(), debugShowCheckedModeBanner: false, home: BriefPage(app: app)));
    await t.pump();
  }

  testWidgets('four different sides', (t) async {
    await show(t);
    await t.tap(find.text('4 different sides'));
    await t.pumpAndSettle();
    for (final (i, v) in ['35', '42', '55', '48'].indexed) {
      await t.enterText(find.byType(TextField).at(i), v);
    }
    await t.pumpAndSettle();
    expect(find.textContaining('Area: '), findsOneWidget);
    FocusManager.instance.primaryFocus?.unfocus();
    await t.pumpAndSettle();
    await expectLater(find.byType(BriefPage), matchesGoldenFile('goldens/shape_sides.png'));
  });

  testWidgets('drawing a plot by its corners', (t) async {
    await show(t);
    await t.tap(find.text('Draw any shape'));
    await t.pumpAndSettle();
    final c = t.widget<PlotField>(find.byType(PlotField)).controller;
    final at = t.getRect(find.byWidgetPredicate((w) => w is CustomPaint && w.painter is OutlinePainter));
    // The same place the drawing puts a corner: 40 by 50 ft of room, 330 high.
    final s = [(at.width - 90) / 40, (330 - 70) / 50].reduce((a, b) => a < b ? a : b);
    Offset spot(double x, double y) => at.topLeft + Offset((at.width - 40 * s) / 2 + x * s, (330 - 20 - 50 * s) / 2 + y * s);
    await t.dragFrom(spot(30, 0), Offset(-10 * s, 0));
    await t.pumpAndSettle();
    expect(c.outline, contains((20.0, 0.0)));
    // A plus adds a corner.
    final n = c.drawn.length;
    await t.tapAt(spot(0, 20));
    await t.pumpAndSettle();
    expect(c.drawn.length, n + 1);
    await expectLater(find.byType(BriefPage), matchesGoldenFile('goldens/shape_draw.png'));
    await t.ensureVisible(find.text('Remove corner'));
    await t.pumpAndSettle();
    await t.tap(find.text('Remove corner'));
    await t.pumpAndSettle();
    expect(c.drawn.length, n);
    expect(t.takeException(), isNull);
  });

  testWidgets('plans on odd plots', (t) async {
    t.view.physicalSize = const Size(2000, 1500);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final names = ['four different sides', 'L shape', 'triangle', 'five corners', 'narrower at the back', 'odd flat'];
    final plans = [for (final n in names) generateLayouts(shapes[n]!, count: 1).plans.first];
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(),
      debugShowCheckedModeBanner: false,
      home: Material(
        child: GridView.count(crossAxisCount: 3, childAspectRatio: .89, children: [for (final p in plans) CustomPaint(painter: PlanPainter(p, 0))]),
      ),
    ));
    await expectLater(find.byType(GridView), matchesGoldenFile('goldens/shape_plans.png'));
  });
}
