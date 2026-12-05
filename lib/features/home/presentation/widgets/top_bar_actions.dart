import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app_studio.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/utils/arabic_numbers.dart';
import '../../../../core/widgets/theme_toggle.dart';
import '../../../../data/providers.dart';
import '../../../profile/presentation/friend_requests_screen.dart';
import '../../../../core/icons/app_icons.dart';

/// أزرار الشريط العلوي: الطلبات، المظهر، البحث، ثم الإشعارات.
/// الترتيب والظهور والأيقونات والأحجام كلها من استوديو التخصيص
/// ← تبويب «الشريط العلوي».
class TopBarActions extends ConsumerWidget {
  const TopBarActions({super.key, required this.cfg});

  final AppCfg cfg;

  Widget _button({
    required String tooltip,
    required VoidCallback onPressed,
    required Widget icon,
  }) =>
      IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: icon,
        padding: const EdgeInsets.all(8),
        constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
        visualDensity: VisualDensity.compact,
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final size = cfg.dbl('topIconSize');
    final pendingRequests =
        ref.watch(incomingRequestsProvider).valueOrNull?.length ?? 0;
    final unread = ref
            .watch(notificationsProvider)
            .valueOrNull
            ?.where((n) => !n.isRead)
            .length ??
        0;

    final items = <Widget>[];
    for (final id in cfg.topBarOrder) {
      switch (id) {
        case 'requests':
          if (!cfg.flag('showRequestsBtn')) break;
          items.add(_button(
            tooltip: 'الطلبات',
            onPressed: () => context.push(AppRoutes.requests),
            icon: Badge(
              isLabelVisible:
                  cfg.flag('requestsBadge') && pendingRequests > 0,
              label: Text(toArabicDigits(pendingRequests)),
              child: AppIcon(
                kRequestIcons[cfg.str('requestsIcon')] ??
                    Icons.people_outline_rounded,
                size: size,
              ),
            ),
          ));
        case 'theme':
          if (!cfg.flag('showThemeBtn')) break;
          items.add(ThemeToggle(cfg: cfg));
        case 'search':
          if (!cfg.flag('showSearchBtn')) break;
          items.add(_button(
            tooltip: 'بحث',
            onPressed: () => context.push(AppRoutes.search),
            icon: AppIcon(
              kSearchIcons[cfg.str('searchIcon')] ?? Icons.search_rounded,
              size: size,
            ),
          ));
      }
    }

    items.add(_button(
      tooltip: 'الإشعارات',
      onPressed: () => context.push(AppRoutes.notifications),
      icon: Badge(
        isLabelVisible: unread > 0,
        label: Text(toArabicDigits(unread)),
        child: AppIcon(Icons.notifications_none_rounded, size: size),
      ),
    ));

    return Row(mainAxisSize: MainAxisSize.min, children: items);
  }
}
