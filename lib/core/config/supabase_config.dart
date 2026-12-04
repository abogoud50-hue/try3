/// ضع هنا بيانات مشروعك من Supabase → Project Settings → API
/// (استخدم anon public key فقط، وليس service_role).
class SupabaseConfig {
  const SupabaseConfig._();

  static const url = 'https://YOUR-PROJECT.supabase.co';
  static const anonKey = 'YOUR-ANON-KEY';

  static bool get isConfigured =>
      !url.contains('YOUR-PROJECT') && !anonKey.startsWith('YOUR-');
}
