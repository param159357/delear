import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/furnish.dart';
import '../core/models.dart';
import '../core/walls.dart';
import '../ui/theme.dart' show Unit;
import 'sync.dart';

/// A saved design. The rooms themselves are stored, so a saved home never
/// changes when the generator is improved.
class Project {
  Project({required this.id, required this.name, required this.plan, required this.savedAt, required this.style});
  final String id, name;
  final HomePlan plan;
  final DateTime savedAt;
  final HomeStyle style;

  Project copyWith({String? name, HomeStyle? style, HomePlan? plan}) =>
      Project(id: id, name: name ?? this.name, plan: plan ?? this.plan, savedAt: DateTime.now(), style: style ?? this.style);

  Map<String, dynamic> toJson() => {
        'v': 3, 'id': id, 'name': name, 'savedAt': savedAt.toUtc().toIso8601String(), 'style': style.name,
        'brief': plan.brief.toJson(), 'score': plan.score.toJson(), 'title': plan.title,
        'building': [plan.bx, plan.by, plan.bw, plan.bd], 'carInYard': plan.carInYard,
        'floors': [for (final f in plan.floors) f.toJson()],
      };

  factory Project.fromJson(Map<String, dynamic> j) {
    final brief = Brief.fromJson(j['brief'] as Map<String, dynamic>);
    final floors = <FloorPlan>[];
    for (final (level, rooms) in (j['floors'] as List).indexed) {
      if (rooms is Map<String, dynamic>) {
        floors.add(FloorPlan.fromJson(rooms));
        continue;
      }
      // Versions 1 and 2 kept only the rooms; walls and doors follow from them.
      final floor = FloorPlan(level, [for (final r in rooms as List) Room.fromJson(r as Map<String, dynamic>)]);
      buildWalls(floor, brief);
      // Designs saved by the first version have no furniture of their own.
      if (j['furniture'] case final List all) {
        floor.furniture.addAll([for (final i in all[level] as List) Furniture.fromJson(i as Map<String, dynamic>)]);
      } else {
        furnish(floor);
      }
      floors.add(floor);
    }
    final [bx, by, bw, bd] = [for (final v in j['building'] as List) (v as num).toDouble()];
    return Project(
      id: j['id'] as String,
      name: j['name'] as String,
      savedAt: DateTime.parse(j['savedAt'] as String),
      style: HomeStyle.values.byName(j['style'] as String),
      plan: HomePlan(brief, floors, Score.fromJson(j['score'] as Map<String, dynamic>), j['title'] as String,
          bx: bx, by: by, bw: bw, bd: bd, carInYard: j['carInYard'] as bool),
    );
  }
}

class ProjectStore extends ChangeNotifier {
  ProjectStore(this._prefs) {
    for (final id in _prefs.getStringList(_index) ?? const <String>[]) {
      final raw = _prefs.getString('project.$id');
      if (raw == null) continue;
      try {
        _projects.add(Project.fromJson(jsonDecode(raw) as Map<String, dynamic>));
      } catch (e) {
        // Leave the stored copy untouched: a later update may be able to read it.
        _unreadable.add(id);
        debugPrint('Could not read project $id: $e');
      }
    }
  }

  static const _index = 'projects', _metric = 'metric', _unit = 'unit', _deleted = 'deleted';
  final SharedPreferences _prefs;
  final _projects = <Project>[];
  final _unreadable = <String>[];

  List<Project> get projects => List.unmodifiable(_projects);
  int get unreadable => _unreadable.length;
  Project? byId(String id) => _projects.where((p) => p.id == id).firstOrNull;

  Unit get unit => Unit.values.asNameMap()[_prefs.getString(_unit)] ?? (_prefs.getBool(_metric) ?? false ? Unit.m : Unit.ft);
  Future<void> setUnit(Unit u) => _prefs.setString(_unit, u.name);

  /// The builder's name and phone number for the PDF.
  String get firm => _prefs.getString('firm') ?? '';
  Future<void> setFirm(String v) => _prefs.setString('firm', v);

  Future<void> save(Project p) async {
    final at = _projects.indexWhere((e) => e.id == p.id);
    at < 0 ? _projects.insert(0, p) : _projects[at] = p;
    notifyListeners();
    // The design goes first, so the list never points at something missing.
    final ok = await _prefs.setString('project.${p.id}', jsonEncode(p.toJson())) && await _writeIndex();
    if (!ok) throw StateError('The design could not be saved.');
  }

  /// A second copy to try changes on.
  Future<void> copy(Project p) {
    final now = DateTime.now();
    return save(Project(id: '${now.microsecondsSinceEpoch}', name: '${p.name} copy', plan: p.plan, savedAt: now, style: p.style));
  }

  Future<void> delete(String id) async {
    _projects.removeWhere((e) => e.id == id);
    notifyListeners();
    await _writeIndex();
    await _prefs.remove('project.$id');
    // Remembered so a backup does not bring the design back.
    await _prefs.setString(_deleted, writeTimes(readTimes(_prefs.getString(_deleted))..[id] = DateTime.now()));
  }

  /// Every design and deletion on this phone, for backup.
  List<Entry> get entries => [
        for (final p in _projects) Entry(p.id, p.savedAt, p.toJson()),
        for (final e in readTimes(_prefs.getString(_deleted)).entries) Entry(e.key, e.value, null),
      ];

  /// Takes in newer versions from the backup.
  Future<void> receive(List<Entry> list) async {
    for (final e in list) {
      if (e.data == null) {
        if (byId(e.id) != null) await delete(e.id);
        continue;
      }
      try {
        await save(Project.fromJson(e.data!));
      } catch (error) {
        debugPrint('Could not read design ${e.id} from the backup: $error');
      }
    }
  }

  Future<bool> _writeIndex() => _prefs.setStringList(_index, [for (final p in _projects) p.id, ..._unreadable]);
}
