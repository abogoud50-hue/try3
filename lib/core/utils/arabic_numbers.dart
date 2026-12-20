import '../../app_studio.dart';

bool get _latin => AppStudio.config.value.flag('latinDigits');

/// يحوّل الأرقام اللاتينية إلى أرقام عربية (٠١٢٣…)، إلا إذا اختير
/// «أرقام إنكليزية» من استوديو التخصيص.
String toArabicDigits(Object value) {
  if (_latin) return value.toString();
  const latin = '0123456789';
  const arabic = '٠١٢٣٤٥٦٧٨٩';
  var s = value.toString();
  for (var i = 0; i < latin.length; i++) {
    s = s.replaceAll(latin[i], arabic[i]);
  }
  return s;
}

/// صيغة مختصرة للأعداد: ١٢٠٠ ← "١٫٢ ألف"، ١٥٠٠٠ ← "١٥ ألف".
String compactCount(int n) {
  if (n < 1000) return toArabicDigits(n);
  if (n < 1000000) return '${_scaled(n / 1000)} ألف';
  return '${_scaled(n / 1000000)} مليون';
}

String _scaled(double v) {
  final text =
      v >= 10 ? v.round().toString() : v.toStringAsFixed(1).replaceAll('.0', '');
  return _latin ? text : toArabicDigits(text).replaceAll('.', '٫');
}

/// صياغة عدد المشاهدات لغوياً:
/// ٠ ← لا مشاهدات بعد، ١ ← مشاهدة واحدة، ٢ ← مشاهدتان،
/// ٣–١٠ ← «٣ مشاهدات»، ١١ فأكثر ← «١١ مشاهدة».
String viewsLabel(int n) {
  if (n <= 0) return 'لا مشاهدات بعد';
  if (n == 1) return 'مشاهدة واحدة';
  if (n == 2) return 'مشاهدتان';
  if (n <= 10) return '${toArabicDigits(n)} مشاهدات';
  return '${toArabicDigits(n)} مشاهدة';
}
