/// قواعد الاسم: الأول والأخير إلزاميان والثاني اختياري، بلغة واحدة (عربية فقط أو إنجليزية فقط).
final _arLetters = RegExp(r'^[\u0621-\u064A]+$');
final _enLetters = RegExp(r'^[A-Za-z]+$');

const _minPart = 2;
const _maxPart = 18;

/// يعيد رسالة الخطأ، أو null إن كان الاسم صالحاً.
String? validateFullName(String raw) {
  final parts =
      raw.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();

  if (parts.length < 2 || parts.length > 3) {
    return 'اكتب الاسم الأول والاسم الثالث، والاسم الثاني اختياري';
  }

  final allAr = parts.every(_arLetters.hasMatch);
  final allEn = parts.every(_enLetters.hasMatch);
  if (!allAr && !allEn) {
    return 'اكتب الاسم بلغة واحدة فقط: عربية أو إنجليزية، وبدون أرقام أو رموز';
  }

  if (parts.any((p) => p.length < _minPart || p.length > _maxPart)) {
    return 'كل جزء من الاسم يجب أن يكون من $_minPart إلى $_maxPart حرفاً';
  }
  return null;
}
