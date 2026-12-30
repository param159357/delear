import 'package:shared_preferences/shared_preferences.dart';

import '../ui/pictures.dart';
import 'access.dart';
import 'billing.dart';
import 'cloud.dart';
import 'own_items.dart';
import 'project_store.dart';

/// Everything the screens need. Billing and cloud are null where they are not
/// available, such as in tests or a build without cloud settings.
class App {
  App(this.store, this.access, this.own, {this.billing, this.cloud});
  final ProjectStore store;
  final Access access;
  final OwnItems own;
  late final pictures = Pictures(own);
  final Billing? billing;
  final Cloud? cloud;

  static Future<App> open({bool services = true}) async {
    final prefs = await SharedPreferences.getInstance();
    final store = ProjectStore(prefs), access = Access(prefs);
    return App(store, access, OwnItems(prefs),
        billing: services && Access.charging ? Billing(access) : null, cloud: services ? await Cloud.open(prefs, store, access) : null);
  }
}
