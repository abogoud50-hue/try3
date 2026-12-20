import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/firebase_config.dart';
import '../config/supabase_config.dart';

/// واجهة إشعارات الهاتف (FCM).
abstract class PushService {
  Future<void> initialize();
  Future<String?> deviceToken();

  /// يطلب إذن الإشعارات من المستخدم ويعيد true إن مُنح.
  Future<bool> requestPermission();

  /// هل الإذن ممنوح الآن؟
  Future<bool> isGranted();

  /// يحفظ رمز الجهاز لحساب المستخدم الحالي (إن كان الإذن ممنوحاً).
  Future<void> registerToken();
}

class NoopPushService implements PushService {
  @override
  Future<void> initialize() async {}
  @override
  Future<String?> deviceToken() async => null;
  @override
  Future<bool> requestPermission() async => false;
  @override
  Future<bool> isGranted() async => false;
  @override
  Future<void> registerToken() async {}
}

class FcmPushService implements PushService {
  bool _ready = false;

  @override
  Future<void> initialize() async {
    if (_ready || !FirebaseConfig.isConfigured) return;
    try {
      await Firebase.initializeApp(
        options: const FirebaseOptions(
          apiKey: FirebaseConfig.apiKey,
          appId: FirebaseConfig.appId,
          messagingSenderId: FirebaseConfig.messagingSenderId,
          projectId: FirebaseConfig.projectId,
        ),
      );
      _ready = true;
      FirebaseMessaging.instance.onTokenRefresh.listen((t) => _save(t));
      // عند تسجيل الدخول/الخروج نحدّث رمز الجهاز
      if (SupabaseConfig.isConfigured) {
        Supabase.instance.client.auth.onAuthStateChange.listen((s) {
          if (s.session != null) registerToken();
        });
      }
    } catch (_) {
      _ready = false;
    }
  }

  @override
  Future<String?> deviceToken() async {
    if (!_ready) return null;
    try {
      return await FirebaseMessaging.instance.getToken(
        vapidKey: kIsWeb ? FirebaseConfig.webVapidKey : null,
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<bool> isGranted() async {
    if (!_ready) return false;
    try {
      final s = await FirebaseMessaging.instance.getNotificationSettings();
      return s.authorizationStatus == AuthorizationStatus.authorized ||
          s.authorizationStatus == AuthorizationStatus.provisional;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> requestPermission() async {
    if (!_ready) return false;
    try {
      final s = await FirebaseMessaging.instance.requestPermission();
      final ok = s.authorizationStatus == AuthorizationStatus.authorized ||
          s.authorizationStatus == AuthorizationStatus.provisional;
      if (ok) await registerToken();
      return ok;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> registerToken() async {
    if (!_ready || !await isGranted()) return;
    final t = await deviceToken();
    if (t != null) await _save(t);
  }

  Future<void> _save(String token) async {
    try {
      final sb = Supabase.instance.client;
      if (sb.auth.currentUser == null) return;
      await sb.from('device_tokens').upsert({
        'token': token,
        'user_id': sb.auth.currentUser!.id,
        'platform': kIsWeb ? 'web' : 'android',
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'token');
    } catch (_) {}
  }
}

final pushServiceProvider = Provider<PushService>((ref) => _push);

final PushService _push =
    FirebaseConfig.isConfigured ? FcmPushService() : NoopPushService();

/// يُستدعى من bootstrap.
Future<void> initPush() => _push.initialize();
