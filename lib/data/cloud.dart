import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'access.dart';
import 'project_store.dart';
import 'sync.dart';

/// Optional sign-in by emailed code, and backup of designs. Server rules (see
/// supabase/migrations) let each user reach only their own rows.
class Cloud extends ChangeNotifier {
  Cloud._(this._prefs, this._store, this._access) {
    _store.addListener(_soon);
    _access.addListener(_soon);
    _db.auth.onAuthStateChange.listen((_) {
      notifyListeners();
      _soon();
    }, onError: (Object e) => debugPrint('Sign-in: $e'));
  }

  static const _url = String.fromEnvironment('SUPABASE_URL'), _key = String.fromEnvironment('SUPABASE_KEY');
  static const _last = 'cloud.last';

  /// Null when this build has no cloud settings.
  static Future<Cloud?> open(SharedPreferences prefs, ProjectStore store, Access access) async {
    if (_url.isEmpty || _key.isEmpty) return null;
    try {
      await Supabase.initialize(url: _url, publishableKey: _key);
      return Cloud._(prefs, store, access);
    } catch (e) {
      debugPrint('Cloud is unavailable: $e');
      return null;
    }
  }

  final SharedPreferences _prefs;
  final ProjectStore _store;
  final Access _access;
  SupabaseClient get _db => Supabase.instance.client;
  Timer? _timer;
  bool _running = false, _again = false;

  bool failed = false;
  bool get syncing => _running;
  String? get email => _db.auth.currentUser?.email;
  bool get signedIn => _db.auth.currentUser != null;
  DateTime? get lastBackup => DateTime.tryParse(_prefs.getString(_last) ?? '');

  Future<void> sendCode(String email) => _db.auth.signInWithOtp(email: email);
  Future<void> confirm(String email, String code) => _db.auth.verifyOTP(email: email, token: code, type: OtpType.email);
  Future<void> signOut() async {
    _timer?.cancel();
    await _db.auth.signOut();
    await _prefs.remove(_last);
  }

  /// Removes the account and everything stored with it. Designs on the phone stay.
  Future<void> deleteAccount() async {
    await _db.rpc<void>('delete_account');
    await _db.auth.signOut(scope: SignOutScope.local);
    await _prefs.remove(_last);
  }

  void _soon() {
    if (!signedIn) return;
    _timer?.cancel();
    _timer = Timer(const Duration(seconds: 2), sync);
  }

  Future<void> sync() async {
    if (!signedIn) return;
    if (_running) {
      _again = true;
      return;
    }
    _running = true;
    notifyListeners();
    try {
      final user = _db.auth.currentUser!.id;
      final rows = <Map<String, dynamic>>[];
      const page = 200;
      while (true) {
        final part = await _db.from('designs').select('id, saved_at, data').order('id').range(rows.length, rows.length + page - 1);
        rows.addAll(part);
        if (part.length < page) break;
      }
      final cloud = [
        for (final r in rows) Entry(r['id'] as String, DateTime.parse(r['saved_at'] as String), r['data'] as Map<String, dynamic>?),
      ];
      final diff = compare(_store.entries, cloud);
      await _store.receive(diff.toPhone);
      if (diff.toCloud.isNotEmpty) {
        await _db.from('designs').upsert([
          for (final e in diff.toCloud) {'user_id': user, 'id': e.id, 'saved_at': e.at.toUtc().toIso8601String(), 'data': e.data},
        ]);
      }

      final homes = {for (final r in await _db.from('homes').select('key')) r['key'] as String};
      final mine = _access.homes.difference(homes);
      if (mine.isNotEmpty) {
        await _db.from('homes').upsert([for (final k in mine) {'user_id': user, 'key': k}], ignoreDuplicates: true);
      }
      await _access.addHomes(homes);
      await _prefs.setString(_last, DateTime.now().toIso8601String());
      failed = false;
    } catch (e) {
      debugPrint('Backup failed: $e');
      failed = true;
    }
    _running = false;
    notifyListeners();
    if (_again) {
      _again = false;
      _soon();
    }
  }
}
