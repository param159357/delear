import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import '../core/models.dart';
import '../data/own_items.dart';
import 'engine.dart';

/// Writes the whole 3D home into one web page. It opens in the browser of any
/// phone or computer, without this app and without internet. [packs] are the
/// textures and models the home uses.
Future<File> writeSharedHome(File to, HomePlan plan, HomeStyle style, {required List<String> packs, required OwnItems own, required String title, String about = ''}) async {
  final photos = <String, String>{};
  for (final id in Engine.picturesIn(plan)) {
    if (await own.picture(id) case final p?) photos[id] = Engine.dataUrl(p);
  }
  // "<" could end the script early.
  final data = jsonEncode({'plan': Engine.json(plan, style), 'photos': photos, 'title': title, 'about': about}).replaceAll('<', r'\u003c');
  Future<String> asset(String name) async {
    final b = await rootBundle.load('assets/engine/$name');
    return utf8.decode(b.buffer.asUint8List(b.offsetInBytes, b.lengthInBytes));
  }

  final page = await asset('index.html');
  // The last script on the page is the viewer; what it needs comes before it.
  final cut = page.lastIndexOf('<script>');
  final out = to.openWrite()..write(page.substring(0, cut));
  for (final name in packs) {
    if (!RegExp(r'^[\w-]+$').hasMatch(name)) continue;
    out
      ..write('<script type="text/plain" id="pack-$name">')
      ..write(await asset('$name.js'))
      ..write('</script>\n');
    await out.flush();
  }
  out
    ..write('<script>window.SHARED=$data</script>\n')
    ..write(page.substring(cut));
  await out.close();
  return to;
}
