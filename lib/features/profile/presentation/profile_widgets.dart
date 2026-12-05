import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/theme_x.dart';
import '../../../core/utils/arabic_numbers.dart';
import '../../../core/icons/app_icons.dart';

const kProfileMonths = [
  'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
  'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر',
];

class ProfileCover extends StatelessWidget {
  const ProfileCover({this.url});

  final String? url;

  @override
  Widget build(BuildContext context) {
    const fallback = DecoratedBox(
      decoration: BoxDecoration(gradient: AppColors.brand),
    );
    final u = url;
    if (u == null || u.isEmpty) return fallback;
    return Image.network(
      u,
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) => fallback,
      loadingBuilder: (_, child, progress) => progress == null ? child : fallback,
    );
  }
}

class ProfileRoundButton extends StatelessWidget {
  const ProfileRoundButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.black.withOpacity(0.45),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 42,
            height: 42,
            child: AppIcon(icon, color: Colors.white),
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

class ProfileTabsBar extends StatelessWidget {
  const ProfileTabsBar({required this.index, required this.onChanged});

  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget tab(int i, Widget child, {int flex = 1}) {
      final selected = i == index;
      return Expanded(
        flex: flex,
        child: InkWell(
          onTap: () => onChanged(i),
          child: Container(
            height: 52,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: selected ? context.colors.onSurface : Colors.transparent,
                  width: 3,
                ),
              ),
            ),
            child: IconTheme(
              data: IconThemeData(
                color: selected ? context.colors.onSurface : context.muted,
                size: 26,
              ),
              child: child,
            ),
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: context.hairline),
          bottom: BorderSide(color: context.hairline),
        ),
      ),
      child: Row(
        children: [
          tab(
            0,
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const AppIcon(Icons.article_outlined),
                const SizedBox(width: 8),
                Text(
                  'المنشورات',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color:
                        index == 0 ? context.colors.onSurface : context.muted,
                  ),
                ),
                const AppIcon(Icons.expand_more_rounded, size: 22),
              ],
            ),
            flex: 2,
          ),
          tab(1, const AppIcon(Icons.mode_comment_outlined)),
          tab(2, const AppIcon(Icons.repeat_rounded)),
          tab(3, const AppIcon(Icons.video_library_outlined)),
        ],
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

