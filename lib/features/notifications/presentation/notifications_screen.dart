import '../../../core/widgets/loading_badge.dart';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import '../../../core/widgets/open_profile.dart';
import '../../profile/presentation/friend_requests_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:go_router/go_router.dart';

import '../../../app_studio.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/theme_x.dart';
import '../../../core/widgets/drop.dart' show notificationTypeIcon;
import '../../../core/utils/time_ago.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../data/models/app_notification.dart';
import '../../../data/providers.dart';
import '../../home/presentation/widgets/comment_options_menu.dart';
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
  /// إشعارات حُذفت للتوّ: تختفي فوراً قبل أن يرجع الخادم.
  final _removed = <String>{};

  void _toast(String m) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(m)));

  Future<void> _delete(AppNotification n) async {
    setState(() => _removed.add(n.id));
    try {
      await ref.read(notificationRepositoryProvider).deleteNotification(n.id);
    } catch (_) {
      if (!mounted) return;
      setState(() => _removed.remove(n.id));
      _toast('تعذّر حذف الإشعار. تأكد من تشغيل update22.sql');
    }
  }

  Future<void> _clearAll(List<AppNotification> list) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف كل الإشعارات؟'),
        content: const Text('لا يمكن التراجع عن الحذف.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('حذف')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final ids = [for (final n in list) n.id];
    setState(() => _removed.addAll(ids));
    try {
      await ref.read(notificationRepositoryProvider).clearNotifications();
    } catch (_) {
      if (!mounted) return;
      setState(() => _removed.removeAll(ids));
      _toast('تعذّر حذف الإشعارات. تأكد من تشغيل update22.sql');
    }
  }

  Future<void> _markAllRead() async {
    try {
      await ref.read(socialRepositoryProvider).markNotificationsRead();
      ref.invalidate(notificationsProvider);
    } catch (_) {
      if (mounted) _toast('تعذّر التحديث');
    }
  }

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
    final shown = [
      for (final n in items.valueOrNull ?? const <AppNotification>[])
        if (!_removed.contains(n.id)) n
    ];

    return StudioBuilder(
      builder: (context, cfg) => Scaffold(
        appBar: AppBar(
          title: const Text('الإشعارات'),
          // في الزاوية المقابلة لكلمة «الإشعارات».
          actions: [
            if (cfg.flag('nlMenuBtn') && shown.isNotEmpty)
              PopupMenuButton<String>(
                tooltip: 'خيارات',
                icon: const AppIcon(Icons.more_vert_rounded),
                onSelected: (v) =>
                    v == 'clear' ? _clearAll(shown) : _markAllRead(),
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'read',
                    child: Row(children: const [
                      AppIcon(Icons.done_all_rounded, size: 20),
                      SizedBox(width: 10),
                      Text('تعليم الكل كمقروء'),
                    ]),
                  ),
                  PopupMenuItem(
                    value: 'clear',
                    child: Row(children: [
                      AppIcon(Icons.delete_outline_rounded,
                          size: 20, color: context.colors.error),
                      const SizedBox(width: 10),
                      Text('حذف كل الإشعارات',
                          style: TextStyle(color: context.colors.error)),
                    ]),
                  ),
                ],
              ),
          ],
        ),
        body: items.when(
          skipLoadingOnReload: true,
          skipLoadingOnRefresh: true,
          loading: () => const Center(child: LoadingBadge()),
          error: (e, _) => const Center(child: Text('تعذّر تحميل الإشعارات')),
          data: (_) => RefreshIndicator(
            onRefresh: () async {
              _removed.clear();
              await ref.refresh(notificationsProvider.future);
            },
            child: shown.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: const [
                      SizedBox(height: 160),
                      Center(child: Text('لا توجد إشعارات بعد')),
                    ],
                  )
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    itemCount: shown.length,
                    separatorBuilder: (_, __) => cfg.flag('nlDivider')
                        ? const Divider(indent: 20, endIndent: 20)
                        : const SizedBox.shrink(),
                    itemBuilder: (context, i) => _NotificationTile(
                      key: ValueKey(shown[i].id),
                      item: shown[i],
                      onDelete: () => _delete(shown[i]),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

class _NotificationTile extends ConsumerStatefulWidget {
  const _NotificationTile(
      {super.key, required this.item, required this.onDelete});

  final AppNotification item;
  final VoidCallback onDelete;

  @override
  ConsumerState<_NotificationTile> createState() => _NotificationTileState();
}

class _NotificationTileState extends ConsumerState<_NotificationTile> {
  AppNotification get item => widget.item;

  final _tileKey = GlobalKey();
  OptionsMenuCtl? _opt;
  bool _down = false;
  Offset _pos = Offset.zero;

  @override
  void dispose() {
    final c = _opt;
    if (c != null) {
      c.entry.remove();
      c.dispose();
    }
    super.dispose();
  }

  /// ضغط مطوّل: شريحة «حذف» عائمة فوق ضباب، مع السحب ثم الإفلات للاختيار.
  Future<void> _openOptions(Offset start) async {
    if (_opt != null) return;
    final ro = _tileKey.currentContext?.findRenderObject();
    if (ro is! RenderRepaintBoundary || !ro.attached || !ro.hasSize) return;
    final rect = ro.localToGlobal(Offset.zero) & ro.size;
    final ratio = MediaQuery.of(context).devicePixelRatio;
    ui.Image? img;
    try {
      img = await ro.toImage(pixelRatio: ratio);
    } catch (_) {}
    if (!mounted || _opt != null) {
      img?.dispose();
      return;
    }
    final items = <OptionItem>[
      OptionItem(Icons.delete_outline_rounded, 'حذف', widget.onDelete,
          danger: true),
    ];
    final w = optionChipWidth(context, items);
    final ctl = OptionsMenuCtl(
      tileRect: rect,
      image: img,
      rects: optionRects(context, rect, items.length, w, 20),
      items: items,
      start: start,
      dragging: _down,
      onSelect: _select,
      onClose: _closeOptions,
    );
    _opt = ctl;
    ctl.entry = OverlayEntry(builder: ctl.build);
    Overlay.of(context, rootOverlay: true).insert(ctl.entry);
    HapticFeedback.mediumImpact();
    if (_down) ctl.move(_pos);
  }

  void _closeOptions() {
    final c = _opt;
    if (c == null) return;
    _opt = null;
    c.entry.remove();
    WidgetsBinding.instance.addPostFrameCallback((_) => c.dispose());
  }

  void _select(int i) {
    final c = _opt;
    if (c == null) return;
    final opt = c.items[i];
    _closeOptions();
    HapticFeedback.selectionClick();
    opt.onTap();
  }

  void _optEnd(LongPressEndDetails d) {
    _down = false;
    final c = _opt;
    if (c == null) return;
    c.dragging = false;
    final h = c.hot.value;
    if (h != null) {
      _select(h);
    } else if ((d.globalPosition - c.start).distance > 45) {
      _closeOptions();
    }
    // رُفع الإصبع دون تحريك: تبقى الشريحة ليُضغط عليها.
  }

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
  Widget build(BuildContext context) =>
      StudioBuilder(builder: (context, cfg) {
        final tile = RepaintBoundary(
            key: _tileKey, child: _tile(context, ref, cfg));
        if (!cfg.flag('nlLongPressDelete')) return tile;
        return GestureDetector(
          behavior: HitTestBehavior.translucent,
          onLongPressStart: (d) {
            _down = true;
            _pos = d.globalPosition;
            _openOptions(d.globalPosition);
          },
          onLongPressMoveUpdate: (d) {
            _pos = d.globalPosition;
            _opt?.move(d.globalPosition);
          },
          onLongPressEnd: _optEnd,
          onLongPressCancel: () => _down = false,
          child: tile,
        );
      });

  Widget _tile(BuildContext context, WidgetRef ref, AppCfg cfg) {
    final badge = cfg.dbl('nlBadgeSize');
    final tint = cfg.dbl('nlUnreadTint').round().clamp(0, 80);
    return Container(
      color: item.isRead || tint == 0
          ? null
          : context.colors.primary.withAlpha(tint),
      child: ListTile(
        contentPadding: EdgeInsets.symmetric(
            horizontal: cfg.dbl('nlRowPadH'), vertical: cfg.dbl('nlRowPadV')),
        leading: Stack(
          clipBehavior: Clip.none,
          children: [
            UserAvatar(
                user: item.user,
                radius: cfg.dbl('nlAvatarRadius'),
                openProfile: true),
            if (cfg.flag('nlShowBadge'))
              PositionedDirectional(
                bottom: -2,
                end: -4,
                child: Container(
                  padding: EdgeInsets.all(badge / 3),
                  decoration: BoxDecoration(
                    color: context.colors.surface,
                    shape: BoxShape.circle,
                    border: Border.all(color: context.colors.surface, width: 2),
                  ),
                  child: AppIcon(notificationTypeIcon(item.type),
                      size: badge, color: context.colors.onSurface),
                ),
              ),
          ],
        ),
        onTap: item.type == NotificationType.like && item.postId != null
            ? () => context.push('${AppRoutes.post}/${item.postId}')
            : item.type == NotificationType.bawhMatch
            ? () => context.push(AppRoutes.chat, extra: item.user)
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
        title: DefaultTextStyle.merge(
          style: TextStyle(fontSize: cfg.dbl('nlTitleSize')),
          child: Builder(builder: (c) => Text.rich(_title(c))),
        ),
        subtitle: DefaultTextStyle.merge(
          style: TextStyle(fontSize: cfg.dbl('nlSubSize')),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (item.preview != null && cfg.flag('nlShowPreview'))
                Text(item.preview!,
                    maxLines: 2, overflow: TextOverflow.ellipsis),
              if (cfg.flag('nlShowTime')) Text(timeAgoAr(item.createdAt)),
            ],
          ),
        ),
      ),
    );
  }
}
