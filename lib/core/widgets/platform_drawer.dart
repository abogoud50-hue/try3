import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/providers.dart';
import '../constants/app_constants.dart';
import '../router/app_router.dart';
import '../theme/theme_x.dart';
import 'app_logo.dart';
import 'user_avatar.dart';

/// منصات القائمة الجانبية.
enum AppPlatform { nadim, mursal, bawh }

/// مفتاح القائمة الجانبية (يملكه MainShell).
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

/// قائمة جانبية بعرض ثلث الشاشة وحواف مستقيمة:
/// الحساب في الأعلى، ثم نديم ومرسال وبوح، والإعدادات ومعلومات الإصدار بالأسفل.
class PlatformDrawer extends ConsumerWidget {
  const PlatformDrawer({super.key, required this.current});

  final AppPlatform current;

  static const _route = {
    AppPlatform.nadim: AppRoutes.home,
    AppPlatform.mursal: AppRoutes.mursal,
    AppPlatform.bawh: AppRoutes.bawh,
  };

  static const _names = {
    AppPlatform.nadim: 'نديم',
    AppPlatform.mursal: 'مرسال',
    AppPlatform.bawh: 'بوح',
  };

  void _open(BuildContext context, AppPlatform p) {
    Navigator.of(context).pop();
    if (p == current) return;
    context.go(_route[p]!);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = context.colors;
    final me = ref.watch(currentUserProvider);
    return Drawer(
      width: MediaQuery.sizeOf(context).width / 3,
      shape: const RoundedRectangleBorder(),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: () {
                Navigator.of(context).pop();
                context.go(AppRoutes.profile);
              },
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 20, 8, 12),
                child: Column(
                  children: [
                    UserAvatar(user: me, radius: 28),
                    const SizedBox(height: 8),
                    Text(
                      me.name,
                      maxLines: 2,
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      style: context.textStyles.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 32),
            for (final p in AppPlatform.values) ...[
              _Item(
                platform: p,
                name: _names[p]!,
                selected: p == current,
                onTap: () => _open(context, p),
              ),
              const SizedBox(height: 4),
            ],
            const Spacer(),
            InkWell(
              onTap: () {
                Navigator.of(context).pop();
                context.push(AppRoutes.settings);
              },
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                child: Row(
                  children: [
                    Icon(Icons.settings_rounded, size: 24, color: cs.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text('الإعدادات',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.textStyles.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w800)),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 12),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.verified_rounded, size: 14, color: cs.primary),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text('التطبيق الرسمي',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.textStyles.labelSmall
                                ?.copyWith(fontWeight: FontWeight.w700)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${AppConstants.appNameEn} · v${AppConstants.version}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.textStyles.labelSmall
                        ?.copyWith(color: context.muted),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Item extends StatelessWidget {
  const _Item({
    required this.platform,
    required this.name,
    required this.selected,
    required this.onTap,
  });

  final AppPlatform platform;
  final String name;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    const size = 26.0;
    final Widget logo = switch (platform) {
      AppPlatform.nadim => const AppLogo(size: size, showWordmark: false),
      AppPlatform.mursal => Icon(Icons.send_rounded, size: size, color: cs.primary),
      AppPlatform.bawh => Icon(Icons.favorite_rounded, size: size, color: cs.primary),
    };
    return Material(
      color: selected ? cs.primary.withAlpha(26) : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
          child: Row(
            children: [
              logo,
              const SizedBox(width: 8),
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
