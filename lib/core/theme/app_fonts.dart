import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// خط في مكتبة الخطوط.
/// إن كان [family] غير null فالخط مُضمَّن داخل التطبيق (assets/fonts).
class AppFont {
  const AppFont(this.key, this.label, {this.family});

  final String key;
  final String label;
  final String? family;
}

/// مكتبة الخطوط. IBM Plex Sans Arabic مُضمَّن بملفاته (ترخيص SIL OFL 1.1)
/// بالأوزان 100 – 700، أما Cairo وTajawal فتُحمَّلان عبر google_fonts.
class AppFonts {
  const AppFonts._();

  static const plexKey = 'IBM Plex Sans Arabic';
  static const plexFamily = 'IBMPlexSansArabic';

  static const library = <AppFont>[
    AppFont(plexKey, 'IBM Plex Sans Arabic', family: plexFamily),
    AppFont('Cairo', 'Cairo'),
    AppFont('Tajawal', 'Tajawal'),
  ];

  /// أوزان IBM Plex Sans Arabic المضمّنة.
  static const plexWeights = <int, String>{
    100: 'Thin',
    200: 'ExtraLight',
    300: 'Light',
    400: 'Regular',
    500: 'Medium',
    600: 'SemiBold',
    700: 'Bold',
  };

  /// أي قيمة غير معروفة (أو فارغة) تعني الخط الافتراضي IBM Plex Sans Arabic.
  static String normalize(String key) =>
      library.any((f) => f.key == key) ? key : plexKey;

  static String? embeddedFamily(String key) {
    final k = normalize(key);
    for (final f in library) {
      if (f.key == k) return f.family;
    }
    return null;
  }

  /// يطبّق الخط المختار على كل أنماط النص في الثيم.
  static TextTheme textTheme(String key, TextTheme base) {
    switch (normalize(key)) {
      case 'Cairo':
        return GoogleFonts.cairoTextTheme(base);
      case 'Tajawal':
        return GoogleFonts.tajawalTextTheme(base);
      default:
        return base.apply(fontFamily: plexFamily);
    }
  }

  /// نمط نص بخط محدد؛ المفتاح الفارغ يترك الخط كما هو (خط التطبيق).
  static TextStyle style(String key, TextStyle base) {
    if (key.isEmpty) return base;
    switch (normalize(key)) {
      case 'Cairo':
        return GoogleFonts.cairo(textStyle: base);
      case 'Tajawal':
        return GoogleFonts.tajawal(textStyle: base);
      default:
        return base.copyWith(fontFamily: plexFamily);
    }
  }
}
