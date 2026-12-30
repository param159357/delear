import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../core/models.dart';
import '../data/own_items.dart';
import 'theme.dart';

/// The bundled 3D page. It is a local file with no network access.
class Engine {
  Engine(this.own, {required this.onMessage, required VoidCallback onLoaded}) {
    web
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(paper)
      ..addJavaScriptChannel('Delear', onMessageReceived: (m) {
        final data = jsonDecode(m.message) as Map<String, dynamic>;
        if (data['type'] == 'crash' || data['type'] == 'error') debugPrint('3D engine: ${data['message']}');
        if (kDebugMode && data['type'] == 'pace') debugPrint('3D: ${data['fps']} frames a second at sharpness ${data['ratio']}');
        onMessage(data);
      })
      ..setNavigationDelegate(NavigationDelegate(
        onPageFinished: (_) => onLoaded(),
        onNavigationRequest: (r) => r.url.startsWith('file:///android_asset/') ? NavigationDecision.navigate : NavigationDecision.prevent,
      ))
      ..loadFlutterAsset('assets/engine/index.html');
  }

  /// Off in tests, where there is no browser to show it in.
  static bool get available => WebViewPlatform.instance != null;

  final OwnItems own;
  final void Function(Map<String, dynamic>) onMessage;
  final web = WebViewController();
  final _sent = <String>{};

  Future<void> run(String js) async {
    try {
      await web.runJavaScript(js);
    } catch (e) {
      debugPrint('3D engine did not answer: $e');
    }
  }

  /// Hands over the owner's pictures a plan needs, before the plan itself.
  Future<void> sendPictures(HomePlan plan) async {
    for (final id in picturesIn(plan)) {
      if (!_sent.add(id)) continue;
      final picture = await own.picture(id);
      if (picture == null) continue;
      await run('addPhoto(${jsonEncode(id)}, ${jsonEncode(dataUrl(picture))})');
    }
  }

  /// The owner's own pictures used in a plan.
  static Set<String> picturesIn(HomePlan plan) => {
        for (final f in plan.floors) ...[
          for (final r in f.rooms) ...[?r.walls?.photo, ?r.floor?.photo],
          for (final i in f.furniture) ?i.photo,
        ],
      };

  static String dataUrl(List<int> picture) => 'data:image/${picture.length > 3 && picture[0] == 0x89 ? 'png' : 'jpeg'};base64,${base64Encode(picture)}';

  static Map<String, dynamic> json(HomePlan plan, HomeStyle style) => plan.toJson()..['style'] = style.name;
}
