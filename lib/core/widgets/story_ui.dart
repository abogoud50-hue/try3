import 'package:flutter/material.dart';

import '../theme/theme_x.dart';

// ============================================================
//  هوية موحّدة لأزرار وأوراق القصص والمحرر (محرر الصور ومحرر القصة
//  ومنشئ القصة وعارضها وخصوصيتها): نفس الاستدارة ونفس الألوان.
//   - الأزرار (ممتلئة / شفافة / شرائح): استدارة dsM من الاستوديو.
//   - الأوراق السفلية واللوحات: استدارة علوية dsL من الاستوديو.
//   - الأزرار فوق الصور: ظلّ أسود شفاف + أبيض.
// ============================================================

/// ظلّ الأزرار الطافية فوق الصور والخلفيات الملوّنة.
const Color kStoryScrim = Color(0x61000000);

/// استدارة الأزرار.
BorderRadius get storyButtonRadius => BorderRadius.circular(dsM);

RoundedRectangleBorder get storyButtonShape =>
    RoundedRectangleBorder(borderRadius: storyButtonRadius);

/// استدارة الأوراق السفلية واللوحات.
BorderRadius get storySheetRadius =>
    BorderRadius.vertical(top: Radius.circular(dsL));

/// زر ممتلئ: [bg] و[fg] اختياريان (وإلا من الثيم).
ButtonStyle storyFilledStyle({
  Color? bg,
  Color? fg,
  Size minimumSize = const Size(72, 40),
}) =>
    FilledButton.styleFrom(
      minimumSize: minimumSize,
      shape: storyButtonShape,
      backgroundColor: bg,
      foregroundColor: fg,
      disabledBackgroundColor: fg?.withAlpha(30),
      disabledForegroundColor: fg?.withAlpha(90),
    );

/// زر نصي يطفو فوق صورة أو خلفية القصة (أبيض على ظلّ شفاف).
ButtonStyle storyScrimStyle({
  EdgeInsetsGeometry padding =
      const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
}) =>
    TextButton.styleFrom(
      foregroundColor: Colors.white,
      backgroundColor: kStoryScrim,
      padding: padding,
      shape: storyButtonShape,
    );

/// زر أدوات داخل لوحة المحرر الداكنة.
ButtonStyle storyToolStyle({Color fg = Colors.white}) => TextButton.styleFrom(
      foregroundColor: fg,
      shape: storyButtonShape,
    );

/// ورقة سفلية موحّدة للقصص والمحرر.
Future<T?> showStorySheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
  bool useSafeArea = false,
}) =>
    showModalBottomSheet<T>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: isScrollControlled,
      useSafeArea: useSafeArea,
      showDragHandle: true,
      shape: RoundedRectangleBorder(borderRadius: storySheetRadius),
      builder: builder,
    );
