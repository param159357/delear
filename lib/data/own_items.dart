import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum OwnKind { piece, tile, colour }

/// Something the owner photographed: furniture, a tile or a wall colour.
class OwnItem {
  const OwnItem({required this.id, required this.kind, required this.name, this.type = 'photo', this.color, this.w = 2, this.d = 2, this.h = 2});
  final String id, name;
  final OwnKind kind;
  /// For furniture: a model from the catalogue in the photo's colour, or 'photo' for the picture itself.
  final String type;
  final String? color;

  /// In feet. For a tile, [w] is its side.
  final double w, d, h;

  factory OwnItem.fromJson(Map<String, dynamic> j) => OwnItem(
      id: j['id'] as String, kind: OwnKind.values.byName(j['kind'] as String), name: j['name'] as String, type: j['type'] as String? ?? 'photo', color: j['color'] as String?,
      w: (j['w'] as num).toDouble(), d: (j['d'] as num).toDouble(), h: (j['h'] as num).toDouble());
  Map<String, dynamic> toJson() => {'id': id, 'kind': kind.name, 'name': name, 'type': type, 'color': ?color, 'w': w, 'd': d, 'h': h};
}

/// The owner's own items. The pictures stay on this phone.
class OwnItems extends ChangeNotifier {
  OwnItems(this._prefs) {
    for (final raw in _prefs.getStringList(_key) ?? const <String>[]) {
      try {
        _items.add(OwnItem.fromJson(jsonDecode(raw) as Map<String, dynamic>));
      } catch (e) {
        debugPrint('Could not read an own item: $e');
      }
    }
  }

  static const _key = 'own.items';
  final SharedPreferences _prefs;
  final _items = <OwnItem>[];
  final _cache = <String, Uint8List>{};

  List<OwnItem> of(OwnKind kind) => [for (final i in _items) if (i.kind == kind) i];
  OwnItem? byId(String id) => _items.where((i) => i.id == id).firstOrNull;

  static Future<File> _file(String id) async => File('${(await getApplicationDocumentsDirectory()).path}/own/$id');

  Future<void> add(OwnItem item, Uint8List? picture) async {
    if (picture != null) {
      final f = await _file(item.id);
      await f.parent.create(recursive: true);
      await f.writeAsBytes(picture, flush: true);
      _cache[item.id] = picture;
    }
    _items.insert(0, item);
    await _write();
  }

  /// Takes an item off the list. Its picture stays, as designs may still use it.
  Future<void> remove(OwnItem item) async {
    _items.removeWhere((i) => i.id == item.id);
    await _write();
  }

  Future<void> _write() async {
    notifyListeners();
    await _prefs.setStringList(_key, [for (final i in _items) jsonEncode(i.toJson())]);
  }

  Future<Uint8List?> picture(String id) async {
    if (_cache[id] case final b?) return b;
    try {
      final f = await _file(id);
      if (!await f.exists()) return null;
      return _cache[id] = await f.readAsBytes();
    } catch (e) {
      debugPrint('Could not read picture $id: $e');
      return null;
    }
  }
}
