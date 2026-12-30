import 'package:delear/core/generator.dart';
import 'package:delear/core/models.dart';
import 'package:delear/data/app.dart';
import 'package:delear/ui/edit_page.dart';
import 'package:delear/ui/editor.dart';
import 'package:delear/ui/plan_painter.dart';
import 'package:delear/ui/say_it.dart';
import 'package:delear/ui/share_sheet.dart';
import 'package:delear/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'generator_test.dart' show cases;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  final house = generateLayouts(cases['30x40 house']!).plans.first;

  for (final (width, text) in [(393.0, 1.0), (320.0, 1.6)]) {
    Future<App> show(WidgetTester t, Widget Function(App) page) async {
      t.view.physicalSize = Size(width * 2.75, 780 * 2.75);
      t.view.devicePixelRatio = 2.75;
      t.platformDispatcher.textScaleFactorTestValue = text;
      addTearDown(t.view.reset);
      addTearDown(t.platformDispatcher.clearAllTestValues);
      final app = await App.open(services: false);
      await t.pumpWidget(MaterialApp(theme: buildTheme(), home: page(app)));
      await t.pumpAndSettle();
      return app;
    }

    testWidgets('a change can be typed and taken back at $width', (t) async {
      final editor = Editor(house);
      addTearDown(editor.dispose);
      await show(t, (_) => Scaffold(body: Builder(builder: (c) => TextButton(onPressed: () => sayIt(c, editor), child: const Text('go')))));
      await t.tap(find.text('go'));
      await t.pumpAndSettle();
      t.view.viewInsets = FakeViewPadding(bottom: 300 * 2.75);
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), 'rasoi badi karo');
      await t.testTextInput.receiveAction(TextInputAction.send);
      await t.pumpAndSettle();
      double kitchen() => editor.floor.rooms.firstWhere((r) => r.type == RoomType.kitchen).area;
      final before = house.floors.first.rooms.firstWhere((r) => r.type == RoomType.kitchen).area;
      expect(kitchen(), greaterThan(before));
      expect(find.textContaining('Kitchen went from'), findsOneWidget);
      expect(t.getRect(find.byType(TextField)).bottom, lessThan(780 - 300));
      await t.tap(find.text('Undo'));
      await t.pumpAndSettle();
      expect(kitchen(), before);
      await t.enterText(find.byType(TextField), 'blorb');
      await t.tap(find.byTooltip('Change it'));
      await t.pumpAndSettle();
      expect(find.textContaining('did not understand'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('sharing offers a CAD file at $width', (t) async {
      ReportParts? got;
      await show(t, (a) => Scaffold(body: Builder(builder: (c) => TextButton(onPressed: () async => got = await chooseParts(c, a.store, pictures: true), child: const Text('go')))));
      await t.tap(find.text('go'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await t.ensureVisible(find.textContaining('CAD file'));
      await t.pumpAndSettle();
      await t.tap(find.textContaining('CAD file'));
      await t.pumpAndSettle();
      expect(got?.cad, isTrue);
    });

    testWidgets('the edit page has fronts and ceilings at $width', (t) async {
      HomePlan? out;
      await show(t, (a) => Scaffold(body: Builder(builder: (c) => TextButton(onPressed: () async => out = await Navigator.push(c, MaterialPageRoute<HomePlan>(builder: (_) => EditPage(app: a, plan: house, level: 0))), child: const Text('go')))));
      await t.tap(find.text('go'));
      await t.pumpAndSettle();
      expect(find.byTooltip('Type a change'), findsOneWidget);
      Future<void> press(String tool) async {
        await t.ensureVisible(find.text(tool));
        await t.pumpAndSettle();
        await t.tap(find.text(tool));
        await t.pumpAndSettle();
      }

      await press('Outside');
      await press('Haveli arches');
      await t.tap(find.text('Rooms'));
      await t.pumpAndSettle();
      final living = house.floors.first.rooms.firstWhere((r) => r.type == RoomType.living);
      final plan = find.byWidgetPredicate((w) => w is CustomPaint && w.painter is PlanPainter).first;
      final (o, s) = PlanPainter.frame(t.getSize(plan), house.brief);
      await t.tapAt(t.getRect(plan).topLeft + o + Offset(living.cx, living.cy) * s);
      await t.pumpAndSettle();
      await press('Ceiling');
      await press('Starry lights');
      await t.tap(find.text('Done'));
      await t.pumpAndSettle();
      expect(out!.brief.elevation, 'arches');
      expect(out!.floors.first.room(living.id)!.ceiling, 'stars');
      expect(t.takeException(), isNull);
    });
  }
}
