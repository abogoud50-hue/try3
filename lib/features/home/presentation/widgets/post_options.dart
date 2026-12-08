import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/icons/app_icons.dart';
import '../../../../data/models/post.dart';
import '../../../../data/providers.dart';
import '../../../profile/application/my_posts_notifier.dart';
import '../../application/feed_notifier.dart';
import '../../../../core/theme/theme_x.dart';
import 'post_actions.dart';

/// معرّف المنشور المفتوحة خياراته: يُخفى اسمه ووقته كي لا يحدث تراكب.
final _openPost = ValueNotifier<String?>(null);

class HideWhileOptions extends StatelessWidget {
  const HideWhileOptions(
      {super.key, required this.postId, required this.child});

  final String postId;
  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String?>(
        valueListenable: _openPost,
        child: child,
        builder: (_, id, child) =>
            Opacity(opacity: id == postId ? 0 : 1, child: child),
      );
}

/// زر الثلاث نقاط: ضغطة تفتح شريط الأيقونات، وضغط مطوّل ثم سحب وإفلات يختار.
class PostMoreButton extends StatefulWidget {
  const PostMoreButton(
      {super.key, required this.post, required this.iconSize});

  final Post post;
  final double iconSize;

  @override
  State<PostMoreButton> createState() => _PostMoreButtonState();
}

class _PostMoreButtonState extends State<PostMoreButton> {
  final _hot = ValueNotifier<int?>(null);
  List<Rect> _rects = const [];
  List<(String, String, IconData)> _items = const [];
  OverlayEntry? _menu;

  void _open() {
    if (_menu != null) return;
    final box = context.findRenderObject() as RenderBox;
    final at = box.localToGlobal(box.size.center(Offset.zero));
    final mine = ProviderScope.containerOf(context)
            .read(currentUserProvider)
            .id ==
        widget.post.author.id;
    _items = [
      ('share', 'مشاركة', Icons.share_outlined),
      ('copy', 'نسخ', Icons.copy_rounded),
      if (mine) ...[
        ('privacy', 'خصوصية', Icons.lock_outline_rounded),
        ('delete', 'حذف', Icons.delete_outline_rounded),
      ] else ...[
        ('hide', 'إخفاء', Icons.visibility_off_outlined),
        ('report', 'إبلاغ', Icons.flag_outlined),
      ],
    ];
    // تبدأ من جهة زر الخيارات (مشاركة أولاً) وتمتد نحو وسط الشاشة.
    final screen = MediaQuery.of(context).size.width;
    final dir = at.dx < screen / 2 ? 1.0 : -1.0;
    final scaler = MediaQuery.textScalerOf(context);
    final widths = [
      for (final it in _items)
        (TextPainter(
              text: TextSpan(
                  text: it.$2,
                  style: context.textStyles.labelLarge?.copyWith(
                      fontSize: 12, fontWeight: FontWeight.w700)),
              textDirection: TextDirection.rtl,
              textScaler: scaler,
            )..layout())
                .width +
            36,
    ];
    var edge = box.size.width / 2 + 2;
    final room = (dir > 0 ? screen - at.dx : at.dx) - edge - 8;
    final total = widths.fold(0.0, (a, b) => a + b) + 4 * (widths.length - 1);
    final k = total > room ? room / total : 1.0;
    _rects = [];
    for (final w in widths) {
      _rects.add(Rect.fromCenter(
          center: at.translate(dir * (edge + w * k / 2), 0),
          width: w * k,
          height: 24));
      edge += (w + 4) * k;
    }
    _openPost.value = widget.post.id;
    _hot.value = null;
    HapticFeedback.selectionClick();
    // طبقة Overlay لا نافذة جديدة، كي لا تُلغى اللمسة أثناء السحب.
    final entry = OverlayEntry(
      builder: (ctx) {
        final colors = Theme.of(ctx).colorScheme;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _close,
          child: Material(
            type: MaterialType.transparency,
            child: ValueListenableBuilder<int?>(
              valueListenable: _hot,
              builder: (_, hot, __) => Stack(children: [
                // نفس ضبابية قائمة التفاعلات
                Positioned.fill(
                  child: BackdropFilter(
                    filter: ui.ImageFilter.blur(sigmaX: 7, sigmaY: 7),
                    child: ColoredBox(
                        color: Theme.of(ctx)
                            .scaffoldBackgroundColor
                            .withAlpha(140)),
                  ),
                ),
                for (var i = 0; i < _items.length; i++)
                  Positioned.fromRect(
                    rect: _rects[i],
                    child: AnimatedScale(
                      scale: hot == i ? 1.15 : 1,
                      duration: const Duration(milliseconds: 120),
                      child: GestureDetector(
                        onTap: () => _select(i),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7),
                          decoration: BoxDecoration(
                            color: hot == i ? colors.primary : colors.surface,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                                color: colors.primary.withAlpha(150)),
                          ),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Row(children: [
                              AppIcon(_items[i].$3,
                                  size: 14, color: _tint(i, hot, colors)),
                              const SizedBox(width: 4),
                              Text(_items[i].$2,
                                  style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: _tint(i, hot, colors))),
                            ]),
                          ),
                        ),
                      ),
                    ),
                  ),
              ]),
            ),
          ),
        );
      },
    );
    _menu = entry;
    Overlay.of(context, rootOverlay: true).insert(entry);
  }

  void _close() {
    final m = _menu;
    if (m == null) return;
    _menu = null;
    WidgetsBinding.instance
        .addPostFrameCallback((_) => _openPost.value = null);
    m.remove();
    WidgetsBinding.instance.addPostFrameCallback((_) => m.dispose());
  }

  Color _tint(int i, int? hot, ColorScheme c) => hot == i
      ? c.onPrimary
      : (_items[i].$1 == 'delete' ? Colors.redAccent : c.primary);

  void _select(int i) {
    final id = _items[i].$1;
    _close();
    _runPostAction(context, widget.post, id);
  }

  void _move(Offset p) {
    final i = _rects.indexWhere((r) =>
        p.dx >= r.left - 2 &&
        p.dx <= r.right + 2 &&
        (p.dy - r.center.dy).abs() <= 36);
    final n = i < 0 ? null : i;
    if (n != _hot.value) {
      _hot.value = n;
      if (n != null) HapticFeedback.selectionClick();
    }
  }

  @override
  void dispose() {
    _close();
    _hot.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RawGestureDetector(
        behavior: HitTestBehavior.opaque,
        gestures: {
          TapGestureRecognizer:
              GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
                  TapGestureRecognizer.new, (r) => r.onTap = _open),
          // أقصر من مهلة منطقة المنشور (350) كي لا تفتح قائمة التفاعلات بدلها.
          LongPressGestureRecognizer:
              GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
            () => LongPressGestureRecognizer(
                duration: const Duration(milliseconds: 300)),
            (r) => r
              ..onLongPressStart = ((_) => _open())
              ..onLongPressMoveUpdate = ((d) => _move(d.globalPosition))
              ..onLongPressEnd = (_) {
                final i = _hot.value;
                if (i != null && _menu != null) _select(i);
              },
          ),
        },
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: AppIcon(Icons.more_vert_rounded,
              size: widget.iconSize, color: context.muted),
        ),
      );
}

Future<void> _runPostAction(
    BuildContext context, Post post, String action) async {
  final container = ProviderScope.containerOf(context);
  final messenger = ScaffoldMessenger.of(context);

  void toast(String m) => messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(m)));

  switch (action) {
    case 'share':
      await sharePost(context, post);
    case 'privacy':
      if (!context.mounted) return;
      final v = await showModalBottomSheet<String>(
        useRootNavigator: true,
        context: context,
        showDragHandle: true,
        builder: (ctx) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final e in const {
                'public': ('للجميع', Icons.public_rounded),
                'friends': ('الأصدقاء', Icons.group_rounded),
              }.entries)
                ListTile(
                  leading: AppIcon(e.value.$2),
                  title: Text(e.value.$1),
                  trailing: post.visibility == e.key
                      ? const AppIcon(Icons.check_rounded)
                      : null,
                  onTap: () => Navigator.pop(ctx, e.key),
                ),
            ],
          ),
        ),
      );
      if (v == null || v == post.visibility) return;
      try {
        await container.read(feedProvider.notifier).setVisibility(post.id, v);
        container.read(myPostsProvider.notifier).setVisibilityLocal(post.id, v);
        toast(v == 'friends'
            ? 'أصبح المنشور للأصدقاء فقط'
            : 'أصبح المنشور للجميع');
      } catch (_) {
        toast('تعذّر تعديل الخصوصية. تأكد من تشغيل update13.sql');
      }
    case 'report':
      if (!context.mounted) return;
      const reasons = [
        'محتوى مسيء أو كراهية',
        'تحرّش أو تنمّر',
        'رسائل مزعجة أو إعلانات',
        'معلومات مضلّلة',
        'سبب آخر',
      ];
      final reason = await showModalBottomSheet<String>(
        useRootNavigator: true,
        context: context,
        showDragHandle: true,
        builder: (ctx) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text('سبب الإبلاغ',
                    style:
                        TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              ),
              for (final r in reasons)
                ListTile(title: Text(r), onTap: () => Navigator.pop(ctx, r)),
            ],
          ),
        ),
      );
      if (reason == null) return;
      try {
        await container.read(postRepositoryProvider).reportPost(post.id, reason);
        toast('تم إرسال البلاغ، شكراً لك');
      } catch (_) {
        toast('تعذّر إرسال البلاغ. تأكد من تشغيل update13.sql');
      }
    case 'copy':
      await Clipboard.setData(ClipboardData(text: post.text));
      toast('تم نسخ النص');
    case 'hide':
      container.read(feedProvider.notifier).hide(post.id);
      toast('تم إخفاء المنشور');
    case 'delete':
      if (!context.mounted) return;
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('حذف المنشور؟'),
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
      if (ok != true) return;
      try {
        await container.read(feedProvider.notifier).deletePost(post.id);
        container.invalidate(myProfileProvider);
        container.invalidate(myPostsProvider);
        toast('تم حذف المنشور');
      } catch (_) {
        toast('تعذّر حذف المنشور');
      }
  }
}
