import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:delear/core/generator.dart';
import 'package:delear/core/models.dart';
import 'package:delear/data/app.dart';
import 'package:delear/ui/report.dart';
import 'package:delear/ui/shared_home.dart';
import 'package:delear/ui/theme.dart';
import 'package:delear/ui/viewer_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';

import 'generator_test.dart' show cases;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  final house = generateLayouts(cases['30x40 house']!).plans.first;

  testWidgets('the 3D home is one page with all it needs', (t) async {
    await t.runAsync(() async {
      final app = await App.open(services: false);
      // Every asset, to be sure none of them can break the page.
      final packs = [for (final f in Directory('assets/engine').listSync()) if (f.path.endsWith('.js')) f.uri.pathSegments.last.replaceAll('.js', '')];
      final file = await writeSharedHome(File('build/shared-home.html'), house, HomeStyle.modern, packs: [...packs, '../evil'], own: app.own, title: 'Home </script><b>', about: 'Sharma Builders');
      final page = await file.readAsString();
      for (final p in packs) {
        expect(page, contains('id="pack-$p"'));
      }
      expect(page, isNot(contains('pack-..')));
      expect('</script>'.allMatches(page).length, packs.length + 2);
      final data = RegExp(r'window\.SHARED=(.*)</script>').firstMatch(page)![1]!;
      final j = jsonDecode(data) as Map<String, dynamic>;
      expect(j['title'], 'Home </script><b>');
      expect((j['plan'] as Map)['floors'], hasLength(house.floors.length));
      expect(page.indexOf('window.SHARED='), lessThan(page.lastIndexOf('<script>')));
    });
  });

  testWidgets('the brochure has the front, the plans and every room', (t) async {
    await t.runAsync(() async {
      final jpeg = Uint8List.fromList(img.encodeJpg(img.Image(width: 80, height: 100)));
      final album = <AlbumPage>[
        for (var i = 0; i < 2; i++) (jpeg: jpeg, room: null, level: 0),
        for (final r in house.floors.first.rooms) (jpeg: jpeg, room: r, level: 0),
      ];
      final pdf = await buildBrochure(house, 'Sharma home', album, unit: Unit.ft, firm: 'Sharma Builders');
      final pages = RegExp(r'/Type\s*/Page\b(?!s)').allMatches(latin1.decode(pdf)).length;
      expect(pages, 1 + house.floors.length + ((album.length - 1) / 4).ceil());
    });
  });

  testWidgets('the share menu names every way and fits small phones', (t) async {
    t.view.physicalSize = const Size(320 * 2, 560 * 2);
    t.view.devicePixelRatio = 2;
    t.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
    var chosen = '';
    await t.pumpWidget(MaterialApp(theme: buildTheme(), home: Scaffold(body: Builder(builder: (c) => TextButton(
          onPressed: () async => (await showModalBottomSheet<VoidCallback>(context: c, isScrollControlled: true, builder: (_) => ShareMenu(
                picture: () => chosen = 'picture', album: () => chosen = 'album', brochure: () => chosen = 'brochure', video: () => chosen = 'video', home: () => chosen = 'home')))?.call(),
          child: const Text('go'),
        )))));
    await t.tap(find.text('go'));
    await t.pumpAndSettle();
    expect(find.text('3D home'), findsOneWidget);
    await t.tap(find.text('Brochure'));
    await t.pumpAndSettle();
    expect(chosen, 'brochure');
    expect(t.takeException(), isNull);
  });
}
