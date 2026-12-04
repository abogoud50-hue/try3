import 'arabic_numbers.dart';

String timeAgoAr(DateTime time, {DateTime? now}) {
  final diff = (now ?? DateTime.now()).difference(time);
  if (diff.inMinutes < 1) return 'الآن';
  if (diff.inMinutes < 60) return 'قبل ${toArabicDigits(diff.inMinutes)} د';
  if (diff.inHours < 24) return 'قبل ${toArabicDigits(diff.inHours)} س';
  return 'قبل ${toArabicDigits(diff.inDays)} يوم';
}
