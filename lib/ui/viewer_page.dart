import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../core/models.dart';
import 'theme.dart';

/// Hosts the bundled 3D engine. It is a local page with no network access.
class ViewerPage extends StatefulWidget {
  const ViewerPage({super.key, required this.plan, required this.style});
  final HomePlan plan;
  final HomeStyle style;

  @override
  State<ViewerPage> createState() => _ViewerPageState();
}

class _ViewerPageState extends State<ViewerPage> {
  late HomeStyle _style = widget.style;
  late final WebViewController _web;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(paper)
      ..addJavaScriptChannel('Delear', onMessageReceived: _onMessage)
      ..setNavigationDelegate(NavigationDelegate(
        onPageFinished: (_) {
          final json = widget.plan.toJson()..['style'] = _style.name;
          _web.runJavaScript('loadPlan(${jsonEncode(json)})');
        },
        onNavigationRequest: (r) => r.url.startsWith('file:///android_asset/') ? NavigationDecision.navigate : NavigationDecision.prevent,
      ))
      ..loadFlutterAsset('assets/engine/index.html');
  }

  void _onMessage(JavaScriptMessage m) {
    final data = jsonDecode(m.message) as Map<String, dynamic>;
    if (data['type'] == 'style') _style = HomeStyle.values.byName(data['style'] as String);
    if (data['type'] == 'ready' && mounted) setState(() => _ready = true);
    if (data['type'] == 'photo') _share(base64Decode((data['data'] as String).split(',').last));
    if (kDebugMode && data['type'] == 'pace') debugPrint('3D: ${data['fps']} frames a second at sharpness ${data['ratio']}');
    if (data['type'] == 'crash' || data['type'] == 'error') debugPrint('3D engine: ${data['message']}');
  }

  Future<void> _share(Uint8List photo) async {
    try {
      await SharePlus.instance.share(ShareParams(
        files: [XFile.fromData(photo, mimeType: 'image/jpeg')],
        fileNameOverrides: const ['home-3d.jpg'],
      ));
    } catch (e) {
      debugPrint('Sharing failed: $e');
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not share the picture.')));
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) Navigator.pop(context, _style);
        },
        child: Scaffold(
          appBar: AppBar(title: const Text('3D view'), actions: [
            IconButton(
              tooltip: 'Share a picture of this view',
              icon: const Icon(Icons.photo_camera_outlined),
              onPressed: _ready ? () => _web.runJavaScript('takePhoto()') : null,
            ),
          ]),
          body: SafeArea(top: false, child: WebViewWidget(controller: _web)),
        ),
      );
}
