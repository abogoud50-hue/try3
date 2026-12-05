import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app_studio.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/arabic_numbers.dart';
import '../../../data/providers.dart';
import '../../home/presentation/widgets/composer_sheet.dart';
import '../../../core/icons/app_icons.dart';

const _kBranchIds = ['home', 'explore', 'messages', 'profile'];

class MainShell extends ConsumerWidget {
  const MainShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(unreadMessagesProvider);
    final index = navigationShell.currentIndex;

    return ValueListenableBuilder<AppCfg>(
      valueListenable: AppStudio.config,
      builder: (context, cfg, _) {
        List<SectionCfg> known(bool onlyVisible) => cfg.sections
            .where((s) => _kBranchIds.contains(s.id) && (!onlyVisible || s.visible))
            .toList();
        var secs = known(true);
        if (secs.length < 2) secs = known(false);
        if (secs.length < 2) secs = AppCfg.defaults().sections;
        final sel = secs.indexWhere((s) => _kBranchIds.indexOf(s.id) == index);

        return _scaffold(context, index, secs, sel < 0 ? 0 : sel, unread);
      },
    );
  }

  Widget _scaffold(
      BuildContext context, int index, List<SectionCfg> secs, int selected,
      int unread) {
    return Scaffold(
      body: navigationShell,
      floatingActionButton: index == 0 && AppStudio.config.value.flag('showFab')
          ? DecoratedBox(
              decoration: BoxDecoration(
                gradient: AppColors.brand,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: AppColors.violet.withAlpha(90),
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
                onPressed: () => showComposerSheet(context),
                child: const AppIcon(Icons.edit_rounded, color: Colors.white),
              ),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: selected,
        onDestinationSelected: (i) {
          final b = _kBranchIds.indexOf(secs[i].id);
          navigationShell.goBranch(b, initialLocation: b == index);
        },
        destinations: [
          for (final s in secs)
            NavigationDestination(
              icon: s.id == 'messages'
                  ? Badge(
                      isLabelVisible: unread > 0,
                      label: Text(toArabicDigits(unread)),
                      child: AppIcon(kIcons[s.icon] ?? Icons.star),
                    )
                  : AppIcon(kIcons[s.icon] ?? Icons.star),
              label: s.title,
            ),
        ],
      ),
    );
  }
}
