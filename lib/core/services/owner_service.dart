import 'dart:async';
import 'dart:ui' show PlatformDispatcher;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import 'live_notifications.dart' show rootMessengerKey;

SupabaseClient? get _db =>
    SupabaseConfig.isConfigured ? Supabase.instance.client : null;

/// هل الحساب الحالي هو المالك؟ القرار من الخادم.
Future<bool> checkOwner() async {
  try {
    if (_db?.auth.currentUser == null) return false;
    return await _db!.rpc('is_app_owner') == true;
  } catch (_) {
    return false;
  }
}

final _sent = <String>{};

Future<void> _report(Object error, StackTrace? stack) async {
  try {
    final msg = error.toString();
    // مرة واحدة لكل خطأ، وبحد أقصى ٢٠ لكل تشغيل.
    if (_db?.auth.currentUser == null || _sent.length >= 20 || !_sent.add(msg)) {
      return;
    }
    final st = stack?.toString() ?? '';
    await _db!.from('app_errors').insert({
      'message': msg.substring(0, msg.length.clamp(0, 500)),
      'stack': st.substring(0, st.length.clamp(0, 2000)),
      'platform': kIsWeb ? 'web' : defaultTargetPlatform.name,
    });
  } catch (_) {}
}

/// يلتقط الأخطاء غير المعالجة ويرسلها للمالك.
void installErrorReporting() {
  final old = FlutterError.onError;
  FlutterError.onError = (d) {
    old?.call(d);
    _report(d.exception, d.stack);
  };
  PlatformDispatcher.instance.onError = (e, s) {
    debugPrint('$e\n$s');
    _report(e, s);
    return true;
  };
}

/// تنبيه يظهر للمالك فقط عند وصول أخطاء جديدة (فحص كل دقيقة).
class OwnerAlerts extends StatefulWidget {
  const OwnerAlerts({super.key, required this.child});
  final Widget child;

  @override
  State<OwnerAlerts> createState() => _OwnerAlertsState();
}

class _OwnerAlertsState extends State<OwnerAlerts> {
  Timer? _t;
  int _last = 0;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(minutes: 1), (_) => _check());
  }

  Future<void> _check() async {
    if (!await checkOwner()) return;
    try {
      final rows = await _db!
          .from('app_errors')
          .select('id,message')
          .gt('id', _last)
          .order('id', ascending: false)
          .limit(1);
      if (!mounted || rows.isEmpty) return;
      _last = rows.first['id'] as int;
      rootMessengerKey.currentState?.showSnackBar(SnackBar(
          content: Text('خطأ في التطبيق: ${rows.first['message']}',
              maxLines: 2, overflow: TextOverflow.ellipsis)));
    } catch (_) {}
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
