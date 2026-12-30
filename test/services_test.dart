import 'dart:io';

import 'package:delear/core/edit.dart';
import 'package:delear/core/generator.dart';
import 'package:delear/core/models.dart';
import 'package:delear/data/access.dart';
import 'package:delear/data/app.dart';
import 'package:delear/data/project_store.dart';
import 'package:delear/data/sync.dart';
import 'package:delear/ui/account_page.dart';
import 'package:delear/ui/edit_page.dart';
import 'package:delear/ui/plan_page.dart';
import 'package:delear/ui/plan_painter.dart';
import 'package:delear/ui/pro_page.dart';
import 'package:delear/ui/report.dart';
import 'package:delear/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const flat = Brief(width: 32, depth: 30, kind: PropertyKind.flat);
Brief plot(double w) => Brief(width: w, depth: 40);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('three properties are free, with all their layouts, when charging, then a plan is needed', () async {
    Access.charging = true;
    addTearDown(() => Access.charging = false);
    final a = (await App.open(services: false)).access;
    expect(await a.open(plot(30)), isTrue);
    expect(await a.open(plot(30).copyWith(bedrooms: 3, style: HomeStyle.luxury)), isTrue);
    expect(a.left, 2);
    expect(await a.open(plot(31)), isTrue);
    expect(await a.open(flat), isTrue);
    expect(await a.open(plot(33)), isFalse);
    expect(a.isOpen(plot(31)), isTrue);
    await a.setPro(true);
    expect(await a.open(plot(33)), isTrue);
    await a.setPro(false);
    expect(a.isOpen(plot(33)), isFalse);
  });

  test('everything opens without a plan', () async {
    SharedPreferences.setMockInitialValues({'access.homes': ['a', 'b', 'c']});
    SharedPreferences.resetStatic();
    final a = Access(await SharedPreferences.getInstance());
    for (var w = 20; w < 40; w++) {
      expect(await a.open(Brief(width: w.toDouble(), depth: 40)), isTrue);
    }
    expect(a.homes, hasLength(3));
  });

  test('a paid plan is not cut off by a few days offline', () async {
    final now = DateTime.now().millisecondsSinceEpoch, day = const Duration(days: 1).inMilliseconds;
    SharedPreferences.setMockInitialValues({'access.proSeen': now - 5 * day});
    expect(Access(await SharedPreferences.getInstance()).pro, isTrue);
    SharedPreferences.setMockInitialValues({'access.proSeen': now - 9 * day});
    SharedPreferences.resetStatic();
    expect(Access(await SharedPreferences.getInstance()).pro, isFalse);
  });

  test('backup keeps the newest version and respects deletions', () {
    final t = DateTime.utc(2026), later = t.add(const Duration(hours: 1));
    final d = compare(
      [Entry('same', t, const {}), Entry('newer here', later, const {}), Entry('only here', t, const {}), Entry('deleted here', later, null), Entry('gone', t, null)],
      [Entry('same', t, const {}), Entry('newer here', t, const {}), Entry('only there', t, const {}), Entry('deleted here', t, const {}), Entry('gone there', t, null)],
    );
    expect([for (final e in d.toCloud) e.id], ['newer here', 'only here', 'deleted here']);
    expect([for (final e in d.toPhone) e.id], ['only there']);
  });

  test('two phones end up with the same designs', () async {
    final plan = generateLayouts(flat).plans.first;
    final one = (await App.open(services: false)).store;
    await one.save(Project(id: 'a', name: 'घर', plan: plan, savedAt: DateTime(2026), style: HomeStyle.modern));
    await one.save(Project(id: 'b', name: 'B', plan: plan, savedAt: DateTime(2026), style: HomeStyle.modern));
    final backup = one.entries;
    SharedPreferences.setMockInitialValues({});
    SharedPreferences.resetStatic();
    final two = (await App.open(services: false)).store;
    await two.receive(compare(two.entries, backup).toPhone);
    expect(two.projects.map((p) => p.name), unorderedEquals(['घर', 'B']));
    await two.delete('b');
    await one.receive(compare(one.entries, two.entries).toPhone);
    expect(one.projects.single.id, 'a');
  });

  test('designs edited by hand and old saves both open again', () async {
    final plan = generateLayouts(flat).plans.first, bed = plan.floors.first.furniture.firstWhere((f) => f.type == 'bed');
    final edited = removeFurniture(plan, 0, bed);
    final json = Project(id: 'a', name: 'A', plan: edited, savedAt: DateTime(2026), style: HomeStyle.modern).toJson();
    expect(Project.fromJson(json).plan.toJson(), edited.toJson());
    // The first versions stored rooms only.
    json['floors'] = [for (final f in plan.floors) [for (final r in f.rooms) r.toJson()..remove('side')]];
    (json['brief'] as Map).remove('sharedLeft');
    expect(Project.fromJson(json).plan.toJson(), plan.toJson());
  });

  testWidgets('the PDF has a page for every floor', (tester) async {
    final plan = generateLayouts(const Brief(width: 30, depth: 40, floors: 2, bedrooms: 3, bathrooms: 3, sharedLeft: true)).plans.first;
    await tester.runAsync(() async {
      final pdf = await buildReport(plan, 'शर्मा निवास', unit: Unit.ft);
      File('build/report.pdf').writeAsBytesSync(pdf);
      expect(String.fromCharCodes(pdf.take(5)), '%PDF-');
      expect(RegExp(r'/Type\s*/Page\b').allMatches(String.fromCharCodes(pdf)).length, 2);
      // ignore: avoid_print
      print('PDF: ${pdf.length ~/ 1024} KB');
    });
  });

  testWidgets('furniture and walls can be dragged, undone and kept', (tester) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final plan = generateLayouts(flat).plans.first;
    HomePlan? result;
    final app = await App.open(services: false);
    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(),
      home: Builder(
        builder: (c) => TextButton(
          onPressed: () async => result = await Navigator.push(c, MaterialPageRoute<HomePlan>(builder: (_) => EditPage(app: app, plan: plan, level: 0))),
          child: const Text('go'),
        ),
      ),
    ));
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    final paint = find.byWidgetPredicate((w) => w is CustomPaint && w.painter is PlanPainter);
    Offset at(double x, double y) {
      final box = tester.getRect(paint);
      final (o, s) = PlanPainter.frame(box.size, flat);
      return box.topLeft + o + Offset(x, y) * s;
    }

    HomePlan shown() => (tester.widget<CustomPaint>(paint).painter! as PlanPainter).plan;
    final bed = plan.floors.first.furniture.firstWhere((f) => f.type == 'bed');
    await tester.tapAt(at(bed.x, bed.y));
    await tester.pump();
    expect(find.text('Turn'), findsOneWidget);
    await expectLater(find.byType(EditPage), matchesGoldenFile('goldens/edit_furniture.png'));
    await tester.tap(find.text('Remove'));
    await tester.pump();
    expect(shown().floors.first.furniture.length, plan.floors.first.furniture.length - 1);
    await tester.tap(find.byTooltip('Undo'));
    await tester.pump();
    expect(identical(shown(), plan), isTrue);

    await tester.tap(find.text('Walls'));
    await tester.pump();
    await expectLater(find.byType(EditPage), matchesGoldenFile('goldens/edit_walls.png'));
    var moved = false;
    for (final g in grips(plan.floors.first)) {
      final by = g.max > g.at ? 1.0 : -1.0;
      final from = g.vertical ? at(g.at, g.mid) : at(g.mid, g.at), to = g.vertical ? at(g.at + by, g.mid) : at(g.mid, g.at + by);
      final finger = await tester.startGesture(from);
      await finger.moveTo(Offset.lerp(from, to, .5)!);
      await finger.moveTo(to);
      await finger.up();
      await tester.pump();
      if (!identical(shown(), plan)) {
        moved = true;
        break;
      }
    }
    expect(moved, isTrue);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(result, isNotNull);
    expect(result!.toJson(), isNot(plan.toJson()));
  });

  testWidgets('a fourth property leads to the paid plan', (tester) async {
    Access.charging = true;
    addTearDown(() => Access.charging = false);
    SharedPreferences.setMockInitialValues({'access.homes': ['a', 'b', 'c']});
    SharedPreferences.resetStatic();
    final app = await App.open(services: false);
    await tester.pumpWidget(MaterialApp(theme: buildTheme(), home: PlanPage(app: app, plan: generateLayouts(flat).plans.first)));
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    expect(find.byType(ProPage), findsOneWidget);
    await app.access.setPro(true);
    await tester.pumpAndSettle();
    expect(find.byType(EditPage), findsOneWidget);
  });

  testWidgets('the account page works without cloud settings', (tester) async {
    await tester.pumpWidget(MaterialApp(theme: buildTheme(), home: AccountPage(app: await App.open(services: false))));
    expect(find.text('Backup is off'), findsOneWidget);
    expect(find.text('Everything is free'), findsOneWidget);
  });
}
