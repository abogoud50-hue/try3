import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../router/app_router.dart';
import '../theme/theme_x.dart';
import 'app_logo.dart';

/// المنصات الثلاث التي يتنقّل بينها المستخدم.
enum AppPlatform { nadim, mursal, bawh }

/// قائمة جانبية بعرض ثلث الشاشة تقريباً: اسم كل منصة بخط عريض وبجانبه شعارها.
/// الترتيب: نديم في الأعلى، ثم مرسال، ثم بوح. الضغط ينقل إلى المنصة.
class PlatformDrawer extends StatelessWidget {
  const PlatformDrawer({super.key, required this.current});

  final AppPlatform current;

  static const _route = {
    AppPlatform.nadim: AppRoutes.home,
    AppPlatform.mursal: AppRoutes.mursal,
    AppPlatform.bawh: AppRoutes.bawh,
  };

  void _open(BuildContext context, AppPlatform p) {
    Navigator.of(context).pop(); // يغلق القائمة
    if (p == current) return;
    context.go(_route[p]!);
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width / 3;
    return Drawer(
      width: width < 130 ? 130 : width,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 20, 8, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final p in AppPlatform.values) ...[
                _Item(
                  platform: p,
                  selected: p == current,
                  onTap: () => _open(context, p),
                ),
                const SizedBox(height: 6),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Item extends StatelessWidget {
  const _Item({
    required this.platform,
    required this.selected,
    required this.onTap,
  });

  final AppPlatform platform;
  final bool selected;
  final VoidCallback onTap;

  static const _names = {
    AppPlatform.nadim: 'نديم',
    AppPlatform.mursal: 'مرسال',
    AppPlatform.bawh: 'بوح',
  };

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    return Material(
      color: selected ? cs.primary.withAlpha(26) : Colors.transparent,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
          child: Row(
            children: [
              _PlatformLogo(platform: platform),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _names[platform]!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.textStyles.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: selected ? cs.primary : cs.onSurface,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlatformLogo extends StatelessWidget {
  const _PlatformLogo({required this.platform});

  final AppPlatform platform;

  @override
  Widget build(BuildContext context) {
    const size = 28.0;
    if (platform == AppPlatform.nadim) {
      return const AppLogo(size: size, showWordmark: false);
    }
    final icon = platform == AppPlatform.mursal
        ? Icons.send_rounded
        : Icons.favorite_rounded;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: context.brand,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(icon, size: 16, color: context.colors.onPrimary),
    );
  }
}
