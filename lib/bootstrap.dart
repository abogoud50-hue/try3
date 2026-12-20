import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/config/supabase_config.dart';
import 'core/services/push_service.dart';
import 'data/supabase/account_store.dart';

/// نقطة التهيئة الوحيدة قبل تشغيل التطبيق.
Future<void> bootstrap() async {
  if (SupabaseConfig.isConfigured) {
    await Supabase.initialize(
      url: SupabaseConfig.url,
      anonKey: SupabaseConfig.anonKey,
    );
  }
  if (SupabaseConfig.isConfigured) AccountStore.listen();
  try {
    await initPush();
  } catch (_) {}
}
