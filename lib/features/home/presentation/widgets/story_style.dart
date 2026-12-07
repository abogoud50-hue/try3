import 'dart:ui';

import 'package:flutter/material.dart';

/// عرض مرجعي لتحجيم خط القصة بين المحرر والعارض (نفس الجهاز = نفس النتيجة).
const double _storyRefWidth = 390;

double storyFontFactor(double screenWidth) =>
    (screenWidth / _storyRefWidth).clamp(0.8, 1.5);

/// قيمة bg_color التي تعني «خلفية ضبابية». أي قيمة أخرى = خلفية التطبيق.
const int storyBlurBg = 1;

/// صورة القصة مموّهة خلف المحتوى بمسحة من لون خلفية التطبيق.
Widget storyBlur(ImageProvider image, ThemeData theme) => ClipRect(
      child: ImageFiltered(
        imageFilter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
              color: theme.scaffoldBackgroundColor.withAlpha(130)),
          child: Image(image: image, fit: BoxFit.cover),
        ),
      ),
    );
