import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/config/supabase_config.dart';

/// نقطة التهيئة الوحيدة قبل تشغيل التطبيق.
Future<void> bootstrap() async {
  if (SupabaseConfig.isConfigured) {
    await Supabase.initialize(
      url: SupabaseConfig.url,
      anonKey: SupabaseConfig.anonKey,
    );
  }
}
