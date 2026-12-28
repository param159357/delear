import 'package:shared_preferences/shared_preferences.dart';

import 'access.dart';
import 'billing.dart';
import 'cloud.dart';
import 'project_store.dart';

/// Everything the screens need. Billing and cloud are null where they are not
/// available, such as in tests or a build without cloud settings.
class App {
  App(this.store, this.access, {this.billing, this.cloud});
  final ProjectStore store;
  final Access access;
  final Billing? billing;
  final Cloud? cloud;

  static Future<App> open({bool services = true}) async {
    final prefs = await SharedPreferences.getInstance();
    final store = ProjectStore(prefs), access = Access(prefs);
    return App(store, access,
        billing: services ? Billing(access) : null, cloud: services ? await Cloud.open(prefs, store, access) : null);
  }
}
