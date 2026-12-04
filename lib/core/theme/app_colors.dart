import 'package:flutter/material.dart';

class AppColors {
  const AppColors._();

  static const Color violet = Color(0xFF6A3DF0);
  static const Color violetSoft = Color(0xFFB9A3FF);
  static const Color rose = Color(0xFFFF4F8B);
  static const Color amber = Color(0xFFFFB84D);

  static const Color sand = Color(0xFFFAF7F2);
  static const Color ink = Color(0xFF17142B);
  static const Color night = Color(0xFF0E0C1B);
  static const Color nightSurface = Color(0xFF191630);

  static const LinearGradient brand = LinearGradient(
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
    colors: [violet, rose],
  );

  static const LinearGradient warm = LinearGradient(
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
    colors: [rose, amber],
  );
}
