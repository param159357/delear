import 'package:delear/core/design.dart';
import 'package:delear/core/generator.dart';
import 'package:delear/core/models.dart';
import 'package:delear/data/app.dart';
import 'package:delear/ui/brief_page.dart';
import 'package:delear/ui/edit_page.dart';
import 'package:delear/ui/finishes.dart';
import 'package:delear/ui/results_page.dart';
import 'package:delear/ui/scratch_page.dart';
import 'package:delear/ui/theme.dart';
import 'package:delear/ui/plan_painter.dart';
import 'package:delear/ui/welcome.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<App> show(WidgetTester t, Widget Function(App) page) async {
    t.view.physicalSize = const Size(1080, 2280);
    t.view.devicePixelRatio = 2.75;
    addTearDown(t.view.reset);
    final app = await App.open(services: false);
    await t.pumpWidget(MaterialApp(theme: buildTheme(), debugShowCheckedModeBanner: false, home: page(app)));
    await t.pump();
    return app;
  }


  testWidgets('welcome', (t) async {
    await t.runAsync(() => show(t, (_) => WelcomePage(onStart: () {}, onOwn: () {}, onAccount: () {})));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await t.pump();
    await t.pump(const Duration(milliseconds: 1000));
    await t.pump(const Duration(milliseconds: 1000));
    await t.pumpAndSettle();
  });

  testWidgets('form', (t) async {
    await show(t, (a) => BriefPage(app: a));
    await t.enterText(find.byType(TextField).at(0), '30');
    await t.enterText(find.byType(TextField).at(1), '40');
    await t.tap(find.text('Metres'));
    await t.pumpAndSettle();
    expect(find.text('9.14'), findsOneWidget);
    await t.tap(find.text('Feet + inches'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    await t.drag(find.byType(ListView), const Offset(0, -520));
    await t.pumpAndSettle();
    await t.tap(find.text('North-east'));
    await t.pumpAndSettle();
  });

  testWidgets('an own design from an empty plot', (t) async {
    await show(t, (a) => ScratchPage(app: a));
    await t.enterText(find.byType(TextField).at(0), '30');
    await t.enterText(find.byType(TextField).at(1), '40');
    await t.pump();
    await t.tap(find.text('Start designing'));
    await t.pumpAndSettle();
    expect(find.byType(EditPage), findsOneWidget);
    for (final room in ['Living room', 'Kitchen', 'Bedroom', 'Bathroom']) {
      await t.tap(find.text('Add room'));
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(ActionChip, room));
      await t.pumpAndSettle();
      if (room != 'Bathroom') {
        // Letting go of the new room shows the first tools again.
        final paint = find.byWidgetPredicate((w) => w is CustomPaint && w.painter is PlanPainter);
        await t.tapAt(t.getTopLeft(paint) + const Offset(3, 3));
        await t.pumpAndSettle();
      }
    }
    await t.tap(find.text('Done'));
    await t.pumpAndSettle();
    expect(find.text('Saved to My designs'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('furniture found by name stays above the keyboard', (t) async {
    final plan = generateLayouts(const Brief(width: 30, depth: 40), count: 1).plans.first;
    await show(t, (a) => EditPage(app: a, plan: plan, level: 0));
    await t.tap(find.text('Furniture').last);
    await t.pumpAndSettle();
    t.view.viewInsets = const FakeViewPadding(bottom: 900);
    await t.enterText(find.byType(TextField), 'sofa');
    await t.pumpAndSettle();
    final top = (2280 - 900) / 2.75;
    expect(t.getRect(find.byType(TextField)).bottom, lessThan(top));
    expect(t.getRect(find.text('Sofa, 3 seats')).bottom, lessThan(top));
    expect(t.takeException(), isNull);
  });

  testWidgets('walls, results and colours', (t) async {
    final plans = generateLayouts(const Brief(width: 30, depth: 40, floors: 2, bedrooms: 3, bathrooms: 3, parking: true, pooja: true)).plans;
    await show(t, (a) => ResultsPage(app: a, plans: plans));
    final app = await show(t, (a) => EditPage(key: const ValueKey(1), app: a, plan: plans.first, level: 0));
    await t.tap(find.text('Walls'));
    await t.pump();
    final paint = find.byWidgetPredicate((w) => w is CustomPaint && w.painter is PlanPainter), box = t.getRect(paint);
    final (o, s) = PlanPainter.frame(box.size, plans.first.brief);
    final wall = plans.first.floors.first.walls.firstWhere((w) => w.openings.any((o) => o.kind == OpeningKind.window));
    final win = wall.openings.firstWhere((o) => o.kind == OpeningKind.window), mid = wall.from + (win.from + win.to) / 2;
    await t.tapAt(box.topLeft + o + (wall.vertical ? Offset(wall.at, mid) : Offset(mid, wall.at)) * s);
    await t.pumpAndSettle();
    expect(find.text('Wider'), findsOneWidget);
    await t.tap(find.text('Wider'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    chooseSurface(t.element(find.byType(EditPage)), app, walls: true, room: 'Living').ignore();
    await t.pumpAndSettle();
    expect(advice(plans.first), isEmpty);
  });
}
