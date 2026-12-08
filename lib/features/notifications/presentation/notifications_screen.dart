import 'package:flutter/material.dart';
import '../../../core/widgets/open_profile.dart';
import '../../profile/presentation/friend_requests_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/theme_x.dart';
import '../../../core/utils/time_ago.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../data/models/app_notification.dart';
import '../../../data/providers.dart';
import '../../home/presentation/widgets/comments_sheet.dart';
import '../../home/presentation/widgets/story_viewer.dart';
import '../../../core/icons/app_icons.dart';
import '../../../core/widgets/motion.dart';

class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  @override
  void initState() {
    super.initState();
    final container = ProviderScope.containerOf(context, listen: false);
    Future<void>(() async {
      try {
        await container.read(notificationsProvider.future);
        await container.read(socialRepositoryProvider).markNotificationsRead();
        await Future<void>.delayed(const Duration(milliseconds: 1500));
        container.invalidate(notificationsProvider);
      } catch (_) {}
    });
  }

  @override
  Widget build(BuildContext context) {
    final items = ref.watch(notificationsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('الإشعارات')),
      body: items.when(
        skipLoadingOnReload: true,
        skipLoadingOnRefresh: true,
        loading: () => const SkeletonList(),
        error: (e, _) => const Center(child: Text('تعذّر تحميل الإشعارات')),
        data: (list) => RefreshIndicator(
          onRefresh: () => ref.refresh(notificationsProvider.future),
          child: list.isEmpty
              ? ListView(
                  children: const [
                    SizedBox(height: 160),
                    Center(child: Text('لا توجد إشعارات بعد')),
                  ],
                )
              : ListView.builder(
                  physics: const AlwaysScrollableScrollPhysics(),
                  itemCount: list.length,
                  itemBuilder: (context, i) => _NotificationTile(list[i]),
                ),
        ),
      ),
    );
  }
}

class _NotificationTile extends ConsumerWidget {
  const _NotificationTile(this.item);

  final AppNotification item;

  IconData get _icon => switch (item.type) {
        NotificationType.like => Icons.favorite_rounded,
        NotificationType.comment => Icons.chat_bubble_outline_rounded,
        NotificationType.reply => Icons.reply_rounded,
        NotificationType.follow => Icons.person_add_alt_1_rounded,
        NotificationType.mention => Icons.alternate_email_rounded,
        NotificationType.friendRequest => Icons.group_add_rounded,
        NotificationType.friendAccept => Icons.how_to_reg_rounded,
        NotificationType.storyReaction => Icons.auto_stories_rounded,
      };

  /// الجملة، والضغط على الاسم يفتح الملف الشخصي.
  TextSpan _title(BuildContext context) {
    final name = item.user.name;
    final i = name.isEmpty ? -1 : item.text.indexOf(name);
    final link = WidgetSpan(
      alignment: PlaceholderAlignment.baseline,
      baseline: TextBaseline.alphabetic,
      child: GestureDetector(
        onTap: () => openUserProfile(context, item.user),
        child: Text(name,
            style: DefaultTextStyle.of(context)
                .style
                .copyWith(fontWeight: FontWeight.w800)),
      ),
    );
    if (i < 0) {
      return TextSpan(children: [link, TextSpan(text: ' ${item.text}')]);
    }
    return TextSpan(children: [
      TextSpan(text: item.text.substring(0, i)),
      link,
      TextSpan(text: item.text.substring(i + name.length)),
    ]);
  }

  Future<void> _openMyStory(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final groups = await ref.refresh(storiesProvider.future);
      final me = ref.read(currentUserProvider);
      final mine = groups.where((g) => g.user.id == me.id).toList();
      if (mine.isEmpty) {
        messenger.showSnackBar(
            const SnackBar(content: Text('انتهت هذه القصة')));
        return;
      }
      if (!context.mounted) return;
      await openStories(context, ref, mine, 0);
    } catch (_) {
      messenger.showSnackBar(
          const SnackBar(content: Text('تعذّر فتح القصة')));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      color: item.isRead ? null : context.colors.primary.withAlpha(16),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
        leading: Stack(
          clipBehavior: Clip.none,
          children: [
            UserAvatar(user: item.user, radius: 24, openProfile: true),
            PositionedDirectional(
              bottom: -2,
              end: -4,
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: context.colors.surface,
                  shape: BoxShape.circle,
                  border: Border.all(color: context.colors.surface, width: 2),
                ),
                child: AppIcon(_icon, size: 12, color: context.colors.onSurface),
              ),
            ),
          ],
        ),
        onTap: item.type == NotificationType.like && item.postId != null
            ? () => context.push('${AppRoutes.post}/${item.postId}')
            : item.type == NotificationType.storyReaction
            ? () => _openMyStory(context, ref)
            : item.type == NotificationType.friendRequest
            ? () => Navigator.of(context, rootNavigator: true).push(
                  MaterialPageRoute(
                      builder: (_) => const FriendRequestsScreen()),
                )
            : item.type == NotificationType.friendAccept ||
                    item.type == NotificationType.follow
                ? () => openUserProfile(context, item.user)
                                : (item.type == NotificationType.comment ||
                            item.type == NotificationType.reply ||
                            item.type == NotificationType.mention) &&
                        item.postId != null
                    ? () async {
                        final c = ProviderScope.containerOf(context,
                            listen: false);
                        final post = await c
                            .read(socialRepositoryProvider)
                            .postById(item.postId!);
                        if (post == null || !context.mounted) return;
                        showCommentsSheet(context, post,
                            highlightCommentId: item.commentId);
                      }
                    : null,
        // Builder ليأخذ الاسم نمط عنوان العنصر.
        title: Builder(builder: (c) => Text.rich(_title(c))),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (item.preview != null)
              Text(item.preview!, maxLines: 2, overflow: TextOverflow.ellipsis),
            Text(timeAgoAr(item.createdAt)),
          ],
        ),
      ),
    );
  }
}
