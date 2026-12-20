import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../router/app_router.dart';
import '../theme/theme_x.dart';
import 'app_logo.dart';

/// وجهات القائمة الجانبية الرئيسية.
enum AppPlatform { nadim, explore, messages, profile, mursal, bawh }

/// مفتاح القائمة الجانبية الدائمة (يملكه MainShell).
final GlobalKey<ScaffoldState> appDrawerKey = GlobalKey<ScaffoldState>();

void openAppDrawer(BuildContext context) {
  final s = appDrawerKey.currentState ?? Scaffold.maybeOf(context);
  s?.openDrawer();
}

/// زر القائمة الموحّد للشريط العلوي.
class DrawerButton2 extends StatelessWidget {
  const DrawerButton2({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: 'القائمة',
        icon: const Icon(Icons.menu_rounded),
        onPressed: () => openAppDrawer(context),
      );
}

/// القائمة الرئيسية الدائمة للتطبيق: حواف مستقيمة وزر الإعدادات أسفلها.
class PlatformDrawer extends StatelessWidget {
  const PlatformDrawer({super.key, required this.current});

  final AppPlatform current;

  static const _route = {
    AppPlatform.nadim: AppRoutes.home,
    AppPlatform.explore: AppRoutes.explore,
    AppPlatform.messages: AppRoutes.messages,
    AppPlatform.profile: AppRoutes.profile,
    AppPlatform.mursal: AppRoutes.mursal,
    AppPlatform.bawh: AppRoutes.bawh,
  };

  static const _names = {
    AppPlatform.nadim: 'نديم',
    AppPlatform.explore: 'استكشف',
    AppPlatform.messages: 'الرسائل',
    AppPlatform.profile: 'حسابي',
    AppPlatform.mursal: 'مرسال',
    AppPlatform.bawh: 'بوح',
  };

  static const _icons = {
    AppPlatform.explore: Icons.explore_rounded,
    AppPlatform.messages: Icons.chat_bubble_rounded,
    AppPlatform.profile: Icons.person_rounded,
    AppPlatform.mursal: Icons.send_rounded,
    AppPlatform.bawh: Icons.favorite_rounded,
  };

  void _open(BuildContext context, AppPlatform p) {
    Navigator.of(context).pop();
    if (p == current) return;
    context.go(_route[p]!);
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    final width = MediaQuery.sizeOf(context).width * 0.6;
    return Drawer(
      width: width < 200 ? 200 : (width > 300 ? 300 : width),
      shape: const RoundedRectangleBorder(),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(0, 16, 0, 8),
                children: [
                  for (final p in AppPlatform.values)
                    _Item(
                      name: _names[p]!,
                      leading: p == AppPlatform.nadim
                          ? const AppLogo(size: 26, showWordmark: false)
                          : Icon(_icons[p], size: 24, color: cs.primary),
                      selected: p == current,
                      onTap: () => _open(context, p),
                    ),
                ],
              ),
            ),
            const Divider(height: 1),
            _Item(
              name: 'الإعدادات',
              leading: Icon(Icons.settings_rounded, size: 24, color: cs.primary),
              selected: false,
              onTap: () {
                Navigator.of(context).pop();
                context.push(AppRoutes.settings);
              },
            ),
            const SizedBox(height: 4),
          ],
        ),
      ),
    );
  }
}

class _Item extends StatelessWidget {
  const _Item({
    required this.name,
    required this.leading,
    required this.selected,
    required this.onTap,
  });

  final String name;
  final Widget leading;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    return Material(
      color: selected ? cs.primary.withAlpha(26) : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              SizedBox(width: 28, child: Center(child: leading)),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  name,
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
