import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app_studio.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/theme_x.dart';
import '../../../../core/widgets/user_avatar.dart';
import '../../../../data/models/app_user.dart';
import '../../../../data/models/story.dart';
import '../../../../data/providers.dart';
import 'story_composer_screen.dart';
import 'story_privacy_sheet.dart';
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

    // الترتيب: قصتي أولاً (إن وُجدت) ثم الآخرون
    final ordered = <StoryGroup>[if (mine != null) mine, ...others];

    final storiesList = SizedBox(
      height: 108,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        reverse: true,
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
              onTap: () => mine == null
                  ? showStoryComposer(context)
                  : openStories(context, ref, ordered, 0),
              // ضغط مطوّل أو مزدوج: قائمة دائرية حول دائرة القصة
              onMenu: (center) => _showOwnMenu(
                context,
                center: center,
                canPreview: mine != null,
                onPreview: () => openStories(context, ref, ordered, 0),
              ),
            );
          }
          final g = others[i - 1];
          final index = ordered.indexOf(g);
          return _StoryBubble(
            label: g.user.firstName,
            user: g.user,
            seen: g.allViewed,
            onTap: () => openStories(context, ref, ordered, index),
            onLongPress: () => _otherMenu(context, ref, g),
          );
        },
      ),
    );

    // خط فاصل أسفل القصص بنفس خط الفصل بين المنشورات
    final gap = AppStudio.config.value.dbl('postGap');
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        storiesList,
        Padding(
          padding: EdgeInsets.only(top: 4, bottom: gap / 2),
          child: Divider(height: 1, thickness: 1, color: context.hairline),
        ),
      ],
    );
  }

  /// قائمة قصتي: ثلاثة خيارات بشكل مائل حول الدائرة، بنفس شكل
  /// قائمة اختيار الخصوصية في المنشور، مع ضباب خفيف جداً يزول بأي لمسة خارجها.
  void _showOwnMenu(
    BuildContext context, {
    required Offset center,
    required bool canPreview,
    required VoidCallback onPreview,
  }) {
    final items = <_MenuItem>[
      _MenuItem(Icons.visibility_outlined, 'معاينة قصتي', () {
        if (!canPreview) {
          ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('لا توجد قصة لمعاينتها بعد')));
          return;
        }
        onPreview();
      }, enabled: canPreview),
      _MenuItem(Icons.add_circle_outline_rounded, 'إنشاء قصة',
          () => showStoryComposer(context)),
      _MenuItem(Icons.lock_outline_rounded, 'الخصوصية',
          () => showStoryPrivacySheet(context)),
    ];

    showGeneralDialog<void>(
      context: context,
      useRootNavigator: true,
      barrierDismissible: false,
      barrierLabel: 'إغلاق',
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 170),
      pageBuilder: (ctx, _, __) =>
          _OwnStoryMenu(center: center, items: items),
      transitionBuilder: (_, anim, __, child) => FadeTransition(
        opacity: CurvedAnimation(parent: anim, curve: Curves.easeOut),
        child: child,
      ),
    );
  }

  void _otherMenu(BuildContext context, WidgetRef ref, StoryGroup g) {
    showModalBottomSheet<void>(
      useRootNavigator: true,
      context: context,
      showDragHandle: true,
      builder: (sheetCtx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const AppIcon(Icons.visibility_off_outlined),
              title: Text('إخفاء قصص ${g.user.firstName}'),
              onTap: () async {
                Navigator.pop(sheetCtx);
                try {
                  await ref
                      .read(socialRepositoryProvider)
                      .setStoriesHidden(g.user.id, true);
                  ref.invalidate(storiesProvider);
                } catch (_) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('تعذّر إخفاء القصص')));
                  }
                }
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
    this.seen = false,
    this.onLongPress,
    this.onMenu,
  });

  final String label;
  final AppUser user;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  /// يُستدعى بمركز دائرة الصورة (إحداثيات الشاشة) عند الضغط المطوّل/المزدوج.
  final void Function(Offset center)? onMenu;
  final bool isOwn;
  final bool hasStory;

  /// شاهدتُ كل قصص هذا المستخدم (حلقة رمادية).
  final bool seen;

  @override
  Widget build(BuildContext context) {
    final background = Theme.of(context).scaffoldBackgroundColor;

    void openMenu() {
      final box = context.findRenderObject() as RenderBox?;
      if (box == null || !box.attached) return;
      final topLeft = box.localToGlobal(Offset.zero);
      // مركز الدائرة: منتصف العرض، وعلى بُعد نصف قطرها من الأعلى
      onMenu?.call(topLeft + Offset(box.size.width / 2, 30));
    }

    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      onLongPress: onMenu != null ? openMenu : onLongPress,
      onDoubleTap: onMenu != null ? openMenu : null,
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
                    gradient:
                        ((!isOwn || hasStory) && !seen) ? AppColors.warm : null,
                    border: ((isOwn && !hasStory) || seen)
                        ? Border.all(
                            color: seen
                                ? Theme.of(context)
                                    .colorScheme
                                    .onSurface
                                    .withAlpha(70)
                                : context.hairline,
                            width: 2)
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


class _MenuItem {
  const _MenuItem(this.icon, this.label, this.onTap, {this.enabled = true});

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool enabled;
}

class _OwnStoryMenu extends StatelessWidget {
  const _OwnStoryMenu({required this.center, required this.items});

  final Offset center;
  final List<_MenuItem> items;

  static const double _chipW = 122;
  static const double _chipH = 34;

  // إزاحات الشرائح بالنسبة لمركز الدائرة نحو منتصف الشاشة: سلّم مائل.
  static const _offsets = <Offset>[Offset(98, -2), Offset(72, 42), Offset(46, 86)];

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final pad = MediaQuery.paddingOf(context);
    // الاتجاه نحو منتصف الشاشة أفقياً
    final dir = center.dx > size.width / 2 ? -1.0 : 1.0;

    return Stack(
      children: [
        // ضباب خفيف جداً + أي لمسة خارج القوائم تغلقه معها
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
          Builder(builder: (context) {
            final o = _offsets[i];
            var x = center.dx + dir * o.dx;
            var y = center.dy + o.dy;
            x = x.clamp(8 + _chipW / 2, size.width - 8 - _chipW / 2);
            y = y.clamp(pad.top + 8 + _chipH / 2,
                size.height - pad.bottom - 8 - _chipH / 2);
            return Positioned(
              left: x - _chipW / 2,
              top: y - _chipH / 2,
              width: _chipW,
              height: _chipH,
              child: _OptionChip(
                item: items[i],
                onTap: () {
                  Navigator.of(context).pop();
                  items[i].onTap();
                },
              ),
            );
          }),
      ],
    );
  }
}

/// نفس شكل شريحة الخصوصية في صفحة إنشاء المنشور.
class _OptionChip extends StatelessWidget {
  const _OptionChip({required this.item, required this.onTap});

  final _MenuItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors.primary;
    return Material(
      type: MaterialType.transparency,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Opacity(
          opacity: item.enabled ? 1 : 0.5,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: context.colors.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: c.withAlpha(150)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppIcon(item.icon, size: 16, color: c),
                const SizedBox(width: 7),
                Flexible(
                  child: Text(
                    item.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.textStyles.labelLarge
                        ?.copyWith(
                        color: c, fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
