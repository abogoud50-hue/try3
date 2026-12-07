import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/icons/app_icons.dart';
import '../../../../core/theme/theme_x.dart';

const double _chipH = 30;
const double _chipGap = 6;
const double _chipPadH = 10;
const double _chipIcon = 16;
const double _chipIconGap = 5;

/// خيار في قائمة خيارات التعليق.
class OptionItem {
  const OptionItem(this.icon, this.label, this.onTap, {this.danger = false});

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool danger;
}

/// عرض موحّد للشرائح = أعرض نص + أيقونة + هوامش قليلة (نفس قائمة القصة).
double optionChipWidth(BuildContext context, List<OptionItem> items) {
  final style = context.textStyles.labelLarge
      ?.copyWith(fontSize: 12, fontWeight: FontWeight.w700);
  final scaler = MediaQuery.textScalerOf(context);
  var w = 0.0;
  for (final it in items) {
    final tp = TextPainter(
      text: TextSpan(text: it.label, style: style),
      textDirection: TextDirection.rtl,
      textScaler: scaler,
      maxLines: 1,
    )..layout();
    w = math.max(w, tp.width);
  }
  return (w + 2 * _chipPadH + _chipIcon + _chipIconGap + 4).ceilToDouble();
}

/// صف الشرائح تحت التعليق (أو فوقه إن ضاق المكان)، يبدأ من جهة الصورة
/// ومحاذياً لنص التعليق.
List<Rect> optionRects(
    BuildContext context, Rect tile, int n, double w, double inset) {
  final mq = MediaQuery.of(context);
  final rtl = Directionality.of(context) == TextDirection.rtl;
  final maxBottom = mq.size.height - mq.padding.bottom - 8;
  var top = tile.bottom + 4;
  if (top + _chipH > maxBottom) top = tile.top - 4 - _chipH;
  top = top.clamp(mq.padding.top + 8, maxBottom - _chipH).toDouble();
  return [
    for (var k = 0; k < n; k++)
      rtl
          ? Rect.fromLTWH(
              tile.right - inset - w - k * (w + _chipGap), top, w, _chipH)
          : Rect.fromLTWH(tile.left + inset + k * (w + _chipGap), top, w, _chipH),
  ];
}

/// حالة القائمة المفتوحة (تعيش في الـ Overlay). السحب والإفلات كما في
/// قائمة القصة وقائمة التفاعلات.
class OptionsMenuCtl {
  OptionsMenuCtl({
    required this.tileRect,
    required this.image,
    required this.rects,
    required this.items,
    required this.start,
    required this.dragging,
    required this.onSelect,
    required this.onClose,
  });

  final Rect tileRect;
  final ui.Image? image;
  final List<Rect> rects;
  final List<OptionItem> items;
  final Offset start;
  final void Function(int) onSelect;
  final VoidCallback onClose;
  bool dragging;
  late OverlayEntry entry;
  final hot = ValueNotifier<int?>(null);

  void dispose() {
    hot.dispose();
    image?.dispose();
    entry.dispose();
  }

  void move(Offset p) {
    int? n;
    for (var i = 0; i < rects.length; i++) {
      if (rects[i].inflate(6).contains(p)) {
        n = i;
        break;
      }
    }
    if (n != hot.value) {
      hot.value = n;
      if (n != null) HapticFeedback.selectionClick();
    }
  }

  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Stack(
      children: [
        // ضباب خفيف؛ لمسة خارج الشرائح تغلق القائمة
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onClose,
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 180),
              builder: (_, t, __) => BackdropFilter(
                filter: ui.ImageFilter.blur(
                    sigmaX: 0.01 + 3 * t, sigmaY: 0.01 + 3 * t),
                child: ColoredBox(
                  color: theme.scaffoldBackgroundColor
                      .withAlpha((90 * t).round()),
                ),
              ),
            ),
          ),
        ),
        // التعليق نفسه ضمن التركيز فوق الضباب
        if (image != null)
          Positioned.fromRect(
            rect: tileRect,
            child: IgnorePointer(
              child: RawImage(image: image, fit: BoxFit.fill),
            ),
          ),
        for (var i = 0; i < items.length; i++)
          Positioned.fromRect(
            rect: rects[i],
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: Duration(milliseconds: 170 + i * 40),
              curve: Curves.easeOutBack,
              builder: (_, t, child) => Opacity(
                opacity: t.clamp(0.0, 1.0).toDouble(),
                child: Transform.scale(scale: 0.85 + 0.15 * t, child: child),
              ),
              child: ValueListenableBuilder<int?>(
                valueListenable: hot,
                builder: (_, h, __) => AnimatedScale(
                  scale: h == i ? 1.08 : 1.0,
                  duration: const Duration(milliseconds: 120),
                  curve: Curves.easeOut,
                  child: OptionChip(
                    item: items[i],
                    hot: h == i,
                    onTap: () => onSelect(i),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// نفس شريحة قائمة القصة وشريحة الخصوصية في إنشاء المنشور.
class OptionChip extends StatelessWidget {
  const OptionChip({
    super.key,
    required this.item,
    required this.onTap,
    this.hot = false,
  });

  final OptionItem item;
  final VoidCallback onTap;
  final bool hot;

  @override
  Widget build(BuildContext context) {
    final c = item.danger ? context.colors.error : context.colors.primary;
    final surface = context.colors.surface;
    return Material(
      type: MaterialType.transparency,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: _chipPadH),
          decoration: BoxDecoration(
            color: hot ? Color.alphaBlend(c.withAlpha(36), surface) : surface,
            borderRadius: BorderRadius.circular(_chipH / 2),
            border: Border.all(color: c.withAlpha(hot ? 230 : 150)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppIcon(item.icon, size: _chipIcon, color: c),
              const SizedBox(width: _chipIconGap),
              Flexible(
                child: Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.textStyles.labelLarge?.copyWith(
                      color: c, fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
