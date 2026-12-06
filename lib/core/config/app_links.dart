import 'package:flutter/foundation.dart';

/// روابط المشاركة: رابط المنشور يفتح نسخة الويب من التطبيق.
class AppLinks {
  const AppLinks._();

  /// عنوان موقع التطبيق (GitHub Pages). غيّر YOUR-USER إلى اسم حسابك في GitHub
  /// (أو ضع نطاقك الخاص). يُستخدم فقط في تطبيق الهاتف (APK)؛ على الويب يُؤخذ
  /// العنوان الحالي تلقائياً.
  static const baseUrl = 'https://YOUR-USER.github.io/try3';

  /// أول مقطع من مسارات التطبيق الداخلية. أي شيء يسبقه في العنوان
  /// فهو مسار استضافة الموقع (مثل /try3) وليس جزءاً من مسار الصفحة.
  static const _routeRoots = {
    'home',
    'explore',
    'messages',
    'profile',
    'notifications',
    'requests',
    'search',
    'auth',
    'chat',
    'p',
  };

  static String get base {
    if (kIsWeb) {
      final u = Uri.base;
      // مع استراتيجية المسارات النظيفة يكون العنوان الحالي مثل /try3/home
      // أو /try3/profile، فلا يصح اعتباره أساس الرابط. نقتطع مسار الاستضافة فقط.
      final host = <String>[];
      for (final seg in u.pathSegments) {
        if (seg.isEmpty || _routeRoots.contains(seg)) break;
        host.add(seg);
      }
      final path = host.isEmpty ? '' : '/${host.join('/')}';
      return '${u.origin}$path';
    }
    return baseUrl;
  }

  static String post(String id) => '$base/p/$id';
}
