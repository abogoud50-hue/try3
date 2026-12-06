import 'package:flutter/material.dart';

/// عرض مرجعي لتحجيم خط القصة بين المحرر والعارض (نفس الجهاز = نفس النتيجة).
const double _storyRefWidth = 390;

double storyFontFactor(double screenWidth) =>
    (screenWidth / _storyRefWidth).clamp(0.8, 1.5);

/// خلفيات القصة المتاحة (الأولى بيضاء وهي الافتراضية).
const List<Color> storyBackgrounds = [
  Color(0xFFFFFFFF),
  Color(0xFF111827),
  Color(0xFF2563EB),
  Color(0xFF16A34A),
  Color(0xFFF97316),
  Color(0xFFDB2777),
  Color(0xFF7C3AED),
  Color(0xFFEAB308),
];

/// لون الكتابة المناسب لخلفية القصة (أسود على الفاتح، أبيض على الداكن).
/// [bg] == null يعني القصص القديمة ذات التدرّج الداكن ⇒ أبيض.
Color storyForeground(int? bg) {
  if (bg == null) return Colors.white;
  return ThemeData.estimateBrightnessForColor(Color(bg)) == Brightness.light
      ? Colors.black
      : Colors.white;
}
