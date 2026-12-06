import 'package:flutter/foundation.dart';

/// روابط المشاركة: رابط المنشور يفتح نسخة الويب من التطبيق.
class AppLinks {
  const AppLinks._();

  /// عنوان موقع التطبيق (GitHub Pages). غيّر YOUR-USER إلى اسم حسابك في GitHub
  /// (أو ضع نطاقك الخاص). يُستخدم في التطبيق على الهاتف؛ على الويب يُؤخذ
  /// العنوان الحالي تلقائياً.
  static const baseUrl = 'https://YOUR-USER.github.io/try3';

  static String get base {
    if (kIsWeb) {
      final u = Uri.base;
      final i = u.path.indexOf('/p/');
      var path = i >= 0 ? u.path.substring(0, i) : u.path;
      if (path.endsWith('/')) path = path.substring(0, path.length - 1);
      return '${u.origin}$path';
    }
    return baseUrl;
  }

  static String post(String id) => '$base/p/$id';
}
