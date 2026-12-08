import 'package:flutter/material.dart';

import '../../app_studio.dart';

/// تدرّج الهوية مشتق من ألوان الوضع الحالي (لا ألوان ثابتة).
LinearGradient brandGradientOf(ColorScheme cs) => LinearGradient(
      begin: Alignment.topRight,
      end: Alignment.bottomLeft,
      colors: [cs.primary, Color.lerp(cs.primary, cs.onSurface, 0.28)!],
    );

extension AppThemeX on BuildContext {
  /// تدرّج الهوية: للأزرار العائمة وحلقات القصص والعدّادات.
  LinearGradient get brand => brandGradientOf(Theme.of(this).colorScheme);

  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get textStyles => Theme.of(this).textTheme;
  bool get isDark => Theme.of(this).brightness == Brightness.dark;

  /// لون النصوص الثانوية.
  Color get muted => Theme.of(this).colorScheme.onSurface.withAlpha(140);

  /// لون الخطوط الفاصلة والحدود الخفيفة.
  Color get hairline => Theme.of(this).colorScheme.onSurface.withAlpha(24);
}

/// قياسات الاستدارة الموحّدة (من الاستوديو ← «الحركة» ← «الأشكال الموحّدة»).
double get dsS => AppStudio.config.value.dbl('dsRadiusS');
double get dsM => AppStudio.config.value.dbl('dsRadiusM');
double get dsL => AppStudio.config.value.dbl('dsRadiusL');
