import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app_studio.dart';
import '../../../core/theme/theme_x.dart';
import '../../../core/widgets/platform_drawer.dart';
import '../../home/presentation/widgets/composer_screen.dart';
import '../../../core/icons/app_icons.dart';

const _kBranchPlatforms = [
  AppPlatform.nadim,
  AppPlatform.explore,
  AppPlatform.messages,
  AppPlatform.profile,
];

/// الهيكل الرئيسي: القائمة الجانبية هي القائمة الدائمة الوحيدة (بلا شريط سفلي).
class MainShell extends ConsumerWidget {
  const MainShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final index = navigationShell.currentIndex;
    return PopScope(
      canPop: index == 0,
      // ignore: deprecated_member_use
      onPopInvoked: (didPop) {
        if (didPop) return;
        navigationShell.goBranch(0);
      },
      child: Scaffold(
        key: appDrawerKey,
        drawer: PlatformDrawer(current: _kBranchPlatforms[index]),
        body: navigationShell,
        floatingActionButton: index == 0 && AppStudio.config.value.flag('showFab')
            ? DecoratedBox(
                decoration: BoxDecoration(
                  gradient: context.brand,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Theme.of(context).colorScheme.primary.withAlpha(90),
                      blurRadius: 18,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: FloatingActionButton(
                  backgroundColor: Colors.transparent,
                  elevation: 0,
                  focusElevation: 0,
                  hoverElevation: 0,
                  highlightElevation: 0,
                  shape: const CircleBorder(),
                  onPressed: () => openComposer(context),
                  child: AppIcon(Icons.edit_rounded,
                      color: Theme.of(context).colorScheme.onPrimary),
                ),
              )
            : null,
      ),
    );
  }
}
