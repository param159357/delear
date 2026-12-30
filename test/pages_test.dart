import 'dart:io';

import 'package:delear/core/generator.dart';
import 'package:delear/core/models.dart';
import 'package:delear/data/app.dart';
import 'package:delear/data/project_store.dart';
import 'package:delear/ui/compare_page.dart';
import 'package:delear/ui/home_page.dart';
import 'package:delear/ui/report.dart';
import 'package:delear/ui/review_page.dart';
import 'package:delear/ui/share_sheet.dart';
import 'package:delear/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final plans = generateLayouts(const Brief(width: 30, depth: 40, floors: 2, bedrooms: 3, bathrooms: 3, parking: true, pooja: true)).plans;

  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<App> show(WidgetTester tester, Widget Function(App) page, {double width = 411, double text = 1}) async {
    tester.view.physicalSize = Size(width * 2, 900 * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final app = await App.open(services: false);
    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(),
      builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(text)), child: child!),
      home: page(app),
    ));
    await tester.pumpAndSettle();
    return app;
  }

  for (final (width, text) in [(411.0, 1.0), (330.0, 1.6)]) {
    testWidgets('the home report opens every page at $width, text $text', (tester) async {
      await show(tester, (a) => ReviewPage(app: a, plan: plans.first), width: width, text: text);
      for (final tab in ['Home check', 'Vastu', 'Wiring', 'Materials']) {
        await tester.ensureVisible(find.text(tab).first);
        await tester.tap(find.text(tab).first);
        await tester.pumpAndSettle();
        if (text == 1) await expectLater(find.byType(ReviewPage), matchesGoldenFile('goldens/report_${tab.split(' ').first.toLowerCase()}.png'));
        await tester.drag(find.byType(ListView).first, const Offset(0, -2500));
        await tester.pumpAndSettle();
      }
    });

    testWidgets('two layouts can be compared at $width, text $text', (tester) async {
      await show(tester, (a) => ComparePage(app: a, choices: [for (final (i, p) in plans.indexed) (name: '${i + 1}. ${p.title}', plan: p, style: HomeStyle.modern, id: null)]), width: width, text: text);
      if (text == 1) await expectLater(find.byType(ComparePage), matchesGoldenFile('goldens/compare.png'));
      await tester.drag(find.byType(ListView).first, const Offset(0, -2500));
      await tester.pumpAndSettle();
      expect(find.text('Open first'), findsOneWidget);
    });
  }

  testWidgets('designs can be renamed and copied', (tester) async {
    final app = await show(tester, (a) => HomePage(app: a));
    await app.store.save(Project(id: 'a', name: 'Plot 7', plan: plans.first, savedAt: DateTime(2026), style: HomeStyle.modern));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More for Plot 7'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rename'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Sharma house');
    await tester.tap(find.widgetWithText(FilledButton, 'Rename'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More for Sharma house'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Make a copy'));
    await tester.pumpAndSettle();
    expect(app.store.projects.map((p) => p.name), ['Sharma house copy', 'Sharma house']);
  });

  testWidgets('the full PDF has every part', (tester) async {
    await tester.runAsync(() async {
      final pdf = await buildReport(plans.first, 'Plot 7', unit: Unit.ft, parts: const ReportParts(vastu: true, wiring: true, costs: true, firm: 'Test Builders, 00000 00000'));
      File('build/report_full.pdf').writeAsBytesSync(pdf);
      expect(RegExp(r'/Type\s*/Page\b').allMatches(String.fromCharCodes(pdf)).length, 7);
      // ignore: avoid_print
      print('Full PDF: ${pdf.length ~/ 1024} KB');
    });
  });
}
