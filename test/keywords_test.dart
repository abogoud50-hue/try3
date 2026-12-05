import 'package:flutter_test/flutter_test.dart';
import 'package:maram/core/utils/keywords.dart';

void main() {
  test('extractKeywords: الوسوم أولاً ويُعدّ كل منشور مرة واحدة', () {
    final hits = extractKeywords([
      'أحب #القراءة اليوم',
      'هل #القراءة مفيدة؟ القراءة ممتعة',
      'سفر',
    ], 'قراء');
    expect(hits.first.keyword, '#القراءة');
    expect(hits.first.count, 2);
    expect(hits.any((h) => h.keyword == 'القراءة' && h.count == 1), isTrue);
  });

  test('extractKeywords: استعلام فارغ يعيد قائمة فارغة', () {
    expect(extractKeywords(['نص'], '  '), isEmpty);
  });
}
