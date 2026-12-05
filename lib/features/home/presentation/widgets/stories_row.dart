import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app_studio.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/theme_x.dart';
import '../../../../core/widgets/user_avatar.dart';
import '../../../../data/models/app_user.dart';
import '../../../../data/models/story.dart';
import '../../../../data/providers.dart';
import 'story_viewer.dart';
import '../../../../core/icons/app_icons.dart';

class StoriesRow extends ConsumerWidget {
  const StoriesRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      ValueListenableBuilder<AppCfg>(
        valueListenable: AppStudio.config,
        builder: (context, cfg, _) => cfg.flag('showStories')
            ? _body(context, ref)
            : const SizedBox.shrink(),
      );

  Widget _body(BuildContext context, WidgetRef ref) {
    final me = ref.watch(currentUserProvider);
    final groups =
        ref.watch(storiesProvider).valueOrNull ?? const <StoryGroup>[];
    StoryGroup? mine;
    final others = <StoryGroup>[];
    for (final g in groups) {
      if (g.user.id == me.id) {
        mine = g;
      } else {
        others.add(g);
      }
    }

    return SizedBox(
      height: 108,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        itemCount: others.length + 1,
        separatorBuilder: (context, i) => const SizedBox(width: 14),
        itemBuilder: (context, i) {
          if (i == 0) {
            return _StoryBubble(
              label: 'قصتك',
              user: me,
              isOwn: true,
              hasStory: mine != null,
              onTap: () => _ownMenu(context, mine),
            );
          }
          final g = others[i - 1];
          return _StoryBubble(
            label: g.user.firstName,
            user: g.user,
            onTap: () => openStories(context, g),
          );
        },
      ),
    );
  }

  void _ownMenu(BuildContext context, StoryGroup? mine) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetCtx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const AppIcon(Icons.add_circle_outline_rounded),
              title: const Text('إضافة قصة'),
              onTap: () {
                Navigator.pop(sheetCtx);
                showStoryComposer(context);
              },
            ),
            if (mine != null)
              ListTile(
                leading: const AppIcon(Icons.play_circle_outline_rounded),
                title: const Text('عرض قصتي'),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  openStories(context, mine);
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _StoryBubble extends StatelessWidget {
  const _StoryBubble({
    required this.label,
    required this.user,
    required this.onTap,
    this.isOwn = false,
    this.hasStory = false,
  });

  final String label;
  final AppUser user;
  final VoidCallback onTap;
  final bool isOwn;
  final bool hasStory;

  @override
  Widget build(BuildContext context) {
    final background = Theme.of(context).scaffoldBackgroundColor;

    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: SizedBox(
        width: 68,
        child: Column(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: (!isOwn || hasStory) ? AppColors.warm : null,
                    border: (isOwn && !hasStory)
                        ? Border.all(color: context.hairline, width: 2)
                        : null,
                  ),
                  child: Container(
                    padding: const EdgeInsets.all(3),
                    decoration:
                        BoxDecoration(shape: BoxShape.circle, color: background),
                    child: UserAvatar(user: user, radius: 24),
                  ),
                ),
                if (isOwn)
                  PositionedDirectional(
                    bottom: 0,
                    end: 0,
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: AppColors.brand,
                        border: Border.all(color: background, width: 2),
                      ),
                      child: const AppIcon(Icons.add, size: 14, color: Colors.white),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.textStyles.labelSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }
}
