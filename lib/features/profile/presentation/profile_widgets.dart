import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/theme_x.dart';
import '../../../core/utils/arabic_numbers.dart';
import '../../../core/icons/app_icons.dart';
import '../../../core/widgets/post_content.dart' show showImageViewer;

const kProfileMonths = [
  'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
  'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر',
];

class ProfileCover extends StatelessWidget {
  const ProfileCover({this.url});

  final String? url;

  @override
  Widget build(BuildContext context) {
    final u = url;
    if (u == null || u.isEmpty) return const ProfileCoverPlaceholder();
    return Image.network(
      u,
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) => const ProfileCoverPlaceholder(),
      loadingBuilder: (_, child, progress) => progress == null
          ? child
          : const ProfileCoverPlaceholder(showLabel: false),
    );
  }
}

/// غلاف افتراضي: صورة رصاصية ضبابية مكتوب عليها «لا يوجد غلاف».
class ProfileCoverPlaceholder extends StatelessWidget {
  const ProfileCoverPlaceholder({this.showLabel = true});

  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final base = dark ? const Color(0xFF3B3E42) : const Color(0xFFB8BCC0);
    final light = dark ? const Color(0xFF55595E) : const Color(0xFFD3D6D9);
    final deep = dark ? const Color(0xFF2A2C2F) : const Color(0xFF9EA3A8);

    Widget blob(Alignment al, double size, Color c) => Align(
          alignment: al,
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(color: c, shape: BoxShape.circle),
          ),
        );

    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: base),
        ClipRect(
          child: ImageFiltered(
            imageFilter: ui.ImageFilter.blur(sigmaX: 26, sigmaY: 26),
            child: Stack(
              fit: StackFit.expand,
              children: [
                blob(const Alignment(-0.9, -0.7), 150, light),
                blob(const Alignment(0.8, 0.9), 170, deep),
                blob(const Alignment(0.1, -0.2), 110, light),
              ],
            ),
          ),
        ),
        if (showLabel)
          Center(
            child: Text(
              'لا يوجد غلاف',
              style: TextStyle(
                color: dark ? Colors.white70 : Colors.black54,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
      ],
    );
  }
}

/// عنصر في قائمة الغلاف (بنفس شكل شرائح «معاينة قصتي»).
class CoverMenuItem {
  const CoverMenuItem(this.icon, this.label, this.onTap);
  final IconData icon;
  final String label;
  final VoidCallback onTap;
}

/// قائمة شرائح تظهر عند مكان اللمس مع ضباب خفيف يزول بأي لمسة خارجها.
void showCoverMenu(
  BuildContext context, {
  required Offset center,
  required List<CoverMenuItem> items,
}) {
  showGeneralDialog<void>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: false,
    barrierLabel: 'إغلاق',
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 170),
    pageBuilder: (ctx, _, __) => _CoverMenu(center: center, items: items),
    transitionBuilder: (_, anim, __, child) => FadeTransition(
      opacity: CurvedAnimation(parent: anim, curve: Curves.easeOut),
      child: child,
    ),
  );
}

class _CoverMenu extends StatelessWidget {
  const _CoverMenu({required this.center, required this.items});

  final Offset center;
  final List<CoverMenuItem> items;

  static const double _w = 164;
  static const double _h = 36;
  static const double _gap = 8;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final pad = MediaQuery.paddingOf(context);
    final totalH = items.length * _h + (items.length - 1) * _gap;
    final x = (center.dx - _w / 2).clamp(8.0, size.width - 8 - _w).toDouble();
    final y = (center.dy - totalH / 2)
        .clamp(pad.top + 8, size.height - pad.bottom - 8 - totalH)
        .toDouble();
    final c = context.colors.primary;

    return Stack(
      children: [
        Positioned.fill(
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (_) => Navigator.of(context).pop(),
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 1.6, sigmaY: 1.6),
              child: ColoredBox(color: Colors.black.withAlpha(18)),
            ),
          ),
        ),
        for (var i = 0; i < items.length; i++)
          Positioned(
            left: x,
            top: y + i * (_h + _gap),
            width: _w,
            height: _h,
            child: Material(
              type: MaterialType.transparency,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  Navigator.of(context).pop();
                  items[i].onTap();
                },
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: BoxDecoration(
                    color: context.colors.surface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: c.withAlpha(150)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppIcon(items[i].icon, size: 16, color: c),
                      const SizedBox(width: 7),
                      Flexible(
                        child: Text(
                          items[i].label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.textStyles.labelLarge?.copyWith(
                              color: c,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class ProfileRoundButton extends StatelessWidget {
  const ProfileRoundButton({
    required this.icon,
    required this.onTap,
    this.size = 42,
    this.iconSize,
  });

  final IconData icon;
  final VoidCallback onTap;
  final double size;
  final double? iconSize;

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.black.withOpacity(0.45),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: size,
            height: size,
            child: AppIcon(icon, color: Colors.white, size: iconSize),
          ),
        ),
      );
}

class ProfileInfo extends StatelessWidget {
  const ProfileInfo(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppIcon(icon, size: 18, color: context.muted),
          const SizedBox(width: 5),
          Flexible(
            child: Text(text,
                style: TextStyle(color: context.muted, fontSize: 15)),
          ),
        ],
      );
}

class ProfileCount extends StatelessWidget {
  const ProfileCount(this.value, this.label);

  final int value;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            toArabicDigits(value),
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
          ),
          const SizedBox(width: 4),
          Text(label, style: TextStyle(color: context.muted, fontSize: 16)),
        ],
      );
}

class ProfilePillButton extends StatelessWidget {
  const ProfilePillButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(48),
          shape: const StadiumBorder(),
          foregroundColor: context.colors.onSurface,
          side: BorderSide(color: context.hairline, width: 1.5),
          textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
        ),
        child: Text(label),
      );
}

/// تبويبان فقط: «الكل» و«الصور».
class ProfileTabsBar extends StatelessWidget {
  const ProfileTabsBar({required this.index, required this.onChanged});

  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget tab(int i, String label) {
      final selected = i == index;
      return Expanded(
        child: InkWell(
          onTap: () => onChanged(i),
          child: Container(
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color:
                      selected ? context.colors.primary : Colors.transparent,
                  width: 3,
                ),
              ),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 16,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                color: selected ? context.colors.onSurface : context.muted,
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: context.hairline)),
      ),
      child: Row(children: [tab(0, 'الكل'), tab(1, 'الصور')]),
    );
  }
}

/// شبكة صور المنشورات (٣ أعمدة) — الضغط يفتح الصورة كاملة.
class ProfileImagesGrid extends StatelessWidget {
  const ProfileImagesGrid({required this.urls});

  final List<String> urls;

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 6,
        crossAxisSpacing: 6,
      ),
      itemCount: urls.length,
      itemBuilder: (context, i) => GestureDetector(
        onTap: () => showImageViewer(context, urls[i]),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Image.network(
            urls[i],
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => ColoredBox(
              color: context.hairline,
              child: AppIcon(Icons.broken_image_outlined, color: context.muted),
            ),
            loadingBuilder: (_, child, progress) => progress == null
                ? child
                : ColoredBox(color: context.hairline),
          ),
        ),
      ),
    );
  }
}

class ProfileEmpty extends StatelessWidget {
  const ProfileEmpty(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 56),
        child: Center(
          child: Text(text, style: TextStyle(color: context.muted)),
        ),
      );
}

