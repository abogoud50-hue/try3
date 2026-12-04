import 'package:flutter_test/flutter_test.dart';
import 'package:maram/core/utils/arabic_numbers.dart';

void main() {
  test('toArabicDigits converts digits', () {
    expect(toArabicDigits(2026), '٢٠٢٦');
  });

  test('compactCount formats counts', () {
    expect(compactCount(999), '٩٩٩');
    expect(compactCount(1000), '١ ألف');
    expect(compactCount(1200), '١٫٢ ألف');
    expect(compactCount(15000), '١٥ ألف');
    expect(compactCount(2500000), '٢٫٥ مليون');
  });
}
