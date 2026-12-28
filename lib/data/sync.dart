import 'dart:convert';

/// One design as the cloud and the phone both describe it. [data] is null for
/// a deleted design.
class Entry {
  const Entry(this.id, this.at, this.data);
  final String id;
  final DateTime at;
  final Map<String, dynamic>? data;
}

/// What each side is missing. The newer version of a design always wins.
({List<Entry> toPhone, List<Entry> toCloud}) compare(Iterable<Entry> phone, Iterable<Entry> cloud) {
  final p = {for (final e in phone) e.id: e}, c = {for (final e in cloud) e.id: e};
  return (
    toPhone: [for (final e in c.values) if (p[e.id]?.at.isBefore(e.at) ?? e.data != null) e],
    toCloud: [for (final e in p.values) if (c[e.id]?.at.isBefore(e.at) ?? e.data != null) e],
  );
}

Map<String, DateTime> readTimes(String? raw) =>
    raw == null ? {} : {for (final e in (jsonDecode(raw) as Map<String, dynamic>).entries) e.key: DateTime.parse(e.value as String)};

String writeTimes(Map<String, DateTime> t) => jsonEncode({for (final e in t.entries) e.key: e.value.toUtc().toIso8601String()});
