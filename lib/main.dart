import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show appFlavor;

import 'data/app.dart';
import 'ui/home_page.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(DelearApp(app: await App.open()));
}

class DelearApp extends StatelessWidget {
  const DelearApp({super.key, required this.app});
  final App app;

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Delear',
        theme: buildTheme(),
        debugShowCheckedModeBanner: appFlavor == 'dev',
        home: HomePage(app: app),
      );
}
