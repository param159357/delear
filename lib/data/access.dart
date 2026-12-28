import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/models.dart';

/// Which properties can be opened in full (3D, editing, PDF, saving).
///
/// Layouts are always free to generate and compare. The first few properties
/// also open in full for free, with every layout of that property included.
class Access extends ChangeNotifier {
  Access(this._prefs);
  final SharedPreferences _prefs;

  static const freeHomes = 3;
  static const _homes = 'access.homes', _proSeen = 'access.proSeen';

  /// Google Play can be out of reach for a while; a paid plan survives that.
  static const _grace = Duration(days: 7);

  static String keyFor(Brief b) =>
      '${b.kind.name}:${b.width.toStringAsFixed(2)}x${b.depth.toStringAsFixed(2)}:${b.facing.name}';

  Set<String> get homes => {...?_prefs.getStringList(_homes)};
  int get left => (freeHomes - homes.length).clamp(0, freeHomes);

  bool get pro {
    final seen = DateTime.fromMillisecondsSinceEpoch(_prefs.getInt(_proSeen) ?? 0);
    return DateTime.now().difference(seen).abs() < _grace;
  }

  bool isOpen(Brief b) => pro || homes.contains(keyFor(b));

  /// Opens a property, using a free one if needed. False when a plan is required.
  Future<bool> open(Brief b) async {
    if (isOpen(b)) return true;
    if (left == 0) return false;
    await addHomes({keyFor(b)});
    return true;
  }

  Future<void> addHomes(Set<String> more) async {
    final all = homes;
    if (all.containsAll(more)) return;
    await _prefs.setStringList(_homes, [...all, ...more.difference(all)]);
    notifyListeners();
  }

  Future<void> setPro(bool on) async {
    final was = pro;
    on ? await _prefs.setInt(_proSeen, DateTime.now().millisecondsSinceEpoch) : await _prefs.remove(_proSeen);
    if (was != on) notifyListeners();
  }
}
