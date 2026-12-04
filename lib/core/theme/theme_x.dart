import 'package:flutter/material.dart';

extension MaramThemeX on BuildContext {
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get textStyles => Theme.of(this).textTheme;
  bool get isDark => Theme.of(this).brightness == Brightness.dark;

  /// لون النصوص الثانوية.
  Color get muted => Theme.of(this).colorScheme.onSurface.withAlpha(140);

  /// لون الخطوط الفاصلة والحدود الخفيفة.
  Color get hairline => Theme.of(this).colorScheme.onSurface.withAlpha(24);
}
