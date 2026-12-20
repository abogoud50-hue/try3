import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// حساب محفوظ على الجهاز للتبديل السريع.
class SavedAccount {
  const SavedAccount({
    required this.id,
    required this.name,
    required this.handle,
    required this.refresh,
  });

  final String id;
  final String name;
  final String handle;
  final String refresh;

  Map<String, dynamic> toJson() =>
      {'id': id, 'name': name, 'handle': handle, 'refresh': refresh};

  static SavedAccount fromJson(Map<String, dynamic> j) => SavedAccount(
        id: j['id'] as String,
        name: (j['name'] as String?) ?? 'مستخدم',
        handle: (j['handle'] as String?) ?? '',
        refresh: j['refresh'] as String,
      );
}

/// حفظ حتى 3 حسابات على الجهاز، والتبديل بينها بدون كلمة مرور.
class AccountStore {
  const AccountStore._();

  static const max = 3;
  static const _key = 'saved_accounts';

  static Future<List<SavedAccount>> all() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_key);
    if (raw == null) return [];
    try {
      return [
        for (final e in jsonDecode(raw) as List)
          SavedAccount.fromJson(e as Map<String, dynamic>)
      ];
    } catch (_) {
      return [];
    }
  }

  static Future<void> _write(List<SavedAccount> l) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_key, jsonEncode([for (final a in l) a.toJson()]));
  }

  /// يحفظ/يحدّث الحساب الحالي. الحساب الرابع يُتجاهل.
  static Future<void> saveSession(Session s) async {
    final refresh = s.refreshToken;
    if (refresh == null) return;
    final meta = s.user.userMetadata ?? const <String, dynamic>{};
    final acc = SavedAccount(
      id: s.user.id,
      name: (meta['name'] as String?) ?? 'مستخدم',
      handle: (meta['handle'] as String?) ?? (s.user.email?.split('@').first ?? ''),
      refresh: refresh,
    );
    final l = await all();
    final i = l.indexWhere((a) => a.id == acc.id);
    if (i >= 0) {
      l[i] = acc;
    } else if (l.length < max) {
      l.add(acc);
    } else {
      return;
    }
    await _write(l);
  }

  static Future<void> remove(String? id) async {
    if (id == null) return;
    final l = await all();
    l.removeWhere((a) => a.id == id);
    await _write(l);
  }

  static void listen() {
    Supabase.instance.client.auth.onAuthStateChange.listen((e) {
      final s = e.session;
      if (s != null &&
          (e.event == AuthChangeEvent.signedIn ||
              e.event == AuthChangeEvent.tokenRefreshed ||
              e.event == AuthChangeEvent.initialSession)) {
        saveSession(s);
      }
    });
  }

  /// يبدّل إلى حساب محفوظ. false إن انتهت صلاحية جلسته.
  static Future<bool> switchTo(SavedAccount a) async {
    try {
      await Supabase.instance.client.auth.setSession(a.refresh);
      return true;
    } catch (_) {
      await remove(a.id);
      return false;
    }
  }

  /// هل الحساب الحالي موقوف مؤقتاً الآن؟
  static Future<bool> isDeactivated() async {
    try {
      final sb = Supabase.instance.client;
      final r = await sb
          .from('profiles')
          .select('deactivated_until')
          .eq('id', sb.auth.currentUser!.id)
          .single();
      final d = r['deactivated_until'] as String?;
      return d != null && DateTime.parse(d).isAfter(DateTime.now());
    } catch (_) {
      return false;
    }
  }
}
