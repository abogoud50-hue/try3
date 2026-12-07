import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app_studio.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/theme_x.dart';
import '../../../../core/widgets/user_avatar.dart';
import '../../../../data/models/app_user.dart';
import '../../../../data/models/story.dart';
import '../../../../data/providers.dart';
import 'story_composer_screen.dart';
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
              // ضغط مزدوج: قائمة حول دائرة القصة. ضغط مطوّل + سحب + إفلات:
              // نفس نظام التفاعلات.
              menuItems: _ownItems(
                context,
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

  /// خيارات قائمة قصتي: معاينة وإنشاء (الخصوصية في شاشة إنشاء القصة وعارضها).
  List<_MenuItem> _ownItems(
    BuildContext context, {
    required bool canPreview,
    required VoidCallback onPreview,
  }) =>
      <_MenuItem>[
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
      ];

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

class _StoryBubble extends StatefulWidget {
  const _StoryBubble({
    required this.label,
    required this.user,
    required this.onTap,
    this.isOwn = false,
    this.hasStory = false,
    this.seen = false,
    this.onLongPress,
    this.menuItems,
  });

  final String label;
  final AppUser user;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  /// خيارات القائمة الدائرية (لقصتي فقط).
  final List<_MenuItem>? menuItems;
  final bool isOwn;
  final bool hasStory;

  /// شاهدتُ كل قصص هذا المستخدم (حلقة رمادية).
  final bool seen;

  @override
  State<_StoryBubble> createState() => _StoryBubbleState();
}

class _StoryBubbleState extends State<_StoryBubble> {
  final _circleKey = GlobalKey();
  bool _menuOpen = false;
  _MenuCtl? _ctl;
  bool _fingerDown = false;
  Offset _start = Offset.zero;

  Widget _circle({required bool showPlus, Key? key}) => _StoryCircle(
        key: key,
        user: widget.user,
        isOwn: widget.isOwn,
        hasStory: widget.hasStory,
        seen: widget.seen,
        showPlus: showPlus,
      );

  Future<void> _openMenu({bool drag = false}) async {
    final items = widget.menuItems;
    if (items == null || _menuOpen) return;
    final box = _circleKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.attached) return;
    final rect = box.localToGlobal(Offset.zero) & box.size;
    final mq = MediaQuery.of(context);
    final ctl = _MenuCtl(
      rects: _menuRects(rect, mq.size, mq.padding, items.length,
          _chipWidth(context, items)),
      start: _start,
      dragging: drag && _fingerDown,
    );
    _ctl = ctl;
    // تُخفى علامة + هنا، وتُرسم الدائرة نفسها (مع حلقتها إن وُجدت) بلا +
    // فوق الضباب وبوضوح كامل.
    setState(() => _menuOpen = true);
    HapticFeedback.mediumImpact();
    if (drag) ctl.move(_start);
    await showGeneralDialog<void>(
      context: context,
      useRootNavigator: true,
      barrierDismissible: false,
      barrierLabel: 'إغلاق',
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 170),
      pageBuilder: (ctx, _, __) => _OwnStoryMenu(
        circleRect: rect,
        items: items,
        ctl: ctl,
        circle: _circle(showPlus: false),
      ),
      transitionBuilder: (_, anim, __, child) => FadeTransition(
        opacity: CurvedAnimation(parent: anim, curve: Curves.easeOut),
        child: child,
      ),
    );
    _ctl = null;
    Future.delayed(const Duration(milliseconds: 400), ctl.dispose);
    if (mounted) setState(() => _menuOpen = false);
  }

  void _close() {
    if (!_menuOpen) return;
    Navigator.of(context, rootNavigator: true).pop();
  }

  void _select(int i) {
    final items = widget.menuItems;
    if (items == null) return;
    _close();
    HapticFeedback.selectionClick();
    items[i].onTap();
  }

  void _lpStart(LongPressStartDetails d) {
    _fingerDown = true;
    _start = d.globalPosition;
    _openMenu(drag: true);
  }

  void _lpMove(LongPressMoveUpdateDetails d) => _ctl?.move(d.globalPosition);

  void _lpEnd(LongPressEndDetails d) {
    _fingerDown = false;
    final c = _ctl;
    if (c == null) return;
    c.dragging = false;
    final hot = c.hot.value;
    if (hot != null) {
      _select(hot);
    } else if ((d.globalPosition - c.start).distance > 45) {
      _close();
    }
    // رُفع الإصبع دون تحريك: تبقى القائمة مفتوحة ليُضغط على خيار.
  }

  void _lpCancel() {
    _fingerDown = false;
    if (_ctl?.dragging ?? false) _close();
  }

  @override
  Widget build(BuildContext context) {
    final own = widget.menuItems != null;
    return GestureDetector(
      onLongPressStart: own ? _lpStart : null,
      onLongPressMoveUpdate: own ? _lpMove : null,
      onLongPressEnd: own ? _lpEnd : null,
      onLongPressCancel: own ? _lpCancel : null,
      onLongPress: own ? null : widget.onLongPress,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: widget.onTap,
        onDoubleTap: own ? () => _openMenu() : null,
        child: SizedBox(
          width: 68,
          child: Column(
            children: [
              _circle(showPlus: widget.isOwn && !_menuOpen, key: _circleKey),
              const SizedBox(height: 6),
              Text(
                widget.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.textStyles.labelSmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// دائرة القصة: الصورة + الحلقة (إن وُجدت) + علامة + اختيارياً.
class _StoryCircle extends StatelessWidget {
  const _StoryCircle({
    super.key,
    required this.user,
    required this.isOwn,
    required this.hasStory,
    required this.seen,
    required this.showPlus,
  });

  final AppUser user;
  final bool isOwn;
  final bool hasStory;
  final bool seen;
  final bool showPlus;

  @override
  Widget build(BuildContext context) {
    final background = Theme.of(context).scaffoldBackgroundColor;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: ((!isOwn || hasStory) && !seen) ? AppColors.warm : null,
            border: ((isOwn && !hasStory) || seen)
                ? Border.all(
                    color: seen
                        ? Theme.of(context).colorScheme.onSurface.withAlpha(70)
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
        if (showPlus)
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

const double _chipH = 30;
const double _chipGap = 6;
const double _chipPadH = 10;
const double _chipIcon = 16;
const double _chipIconGap = 5;

/// مسافة حد الشريحة عن حد دائرة القصة: واحدة لكل الشرائح.
const double _chipEdge = 6;

/// عرض الشريحة = أعرض نص + أيقونة + هوامش قليلة، فتبقى الكلمات محشوة بلا زوائد.
double _chipWidth(BuildContext context, List<_MenuItem> items) {
  final style = context.textStyles.labelLarge
      ?.copyWith(fontSize: 12, fontWeight: FontWeight.w700);
  final scaler = MediaQuery.textScalerOf(context);
  var w = 0.0;
  for (final it in items) {
    final tp = TextPainter(
      text: TextSpan(text: it.label, style: style),
      textDirection: TextDirection.rtl,
      textScaler: scaler,
      maxLines: 1,
    )..layout();
    w = math.max(w, tp.width);
  }
  return (w + 2 * _chipPadH + _chipIcon + _chipIconGap + 4).ceilToDouble();
}

/// مواضع الشرائح (إحداثيات الشاشة): مرتبة عمودياً حول مركز الدائرة نحو منتصف
/// الشاشة، وكل شريحة أقرب نقطة فيها تبعد عن حد الدائرة [_chipEdge] بالضبط.
List<Rect> _menuRects(
    Rect circle, Size screen, EdgeInsets pad, int n, double chipW) {
  final r = circle.width / 2;
  final dir = circle.center.dx > screen.width / 2 ? -1.0 : 1.0;
  final total = n * _chipH + (n - 1) * _chipGap;
  final top0 = circle.center.dy - total / 2;
  final rects = <Rect>[];
  for (var k = 0; k < n; k++) {
    final top = top0 + k * (_chipH + _chipGap);
    final bottom = top + _chipH;
    // أقرب بُعد رأسي بين مركز الدائرة والشريحة
    final dy = circle.center.dy < top
        ? top - circle.center.dy
        : (circle.center.dy > bottom ? circle.center.dy - bottom : 0.0);
    final d = r + _chipEdge;
    final x0 = math.sqrt(math.max(0.0, d * d - dy * dy));
    var cx = circle.center.dx + dir * (x0 + chipW / 2);
    var cy = top + _chipH / 2;
    cx = cx.clamp(8 + chipW / 2, screen.width - 8 - chipW / 2).toDouble();
    cy = cy
        .clamp(pad.top + 8 + _chipH / 2,
            screen.height - pad.bottom - 8 - _chipH / 2)
        .toDouble();
    rects.add(Rect.fromCenter(
        center: Offset(cx, cy), width: chipW, height: _chipH));
  }
  return rects;
}

/// حالة القائمة المفتوحة (السحب والإفلات مثل قائمة التفاعلات).
class _MenuCtl {
  _MenuCtl({required this.rects, required this.start, required this.dragging});

  final List<Rect> rects;
  final Offset start;
  bool dragging;
  final hot = ValueNotifier<int?>(null);

  void move(Offset p) {
    int? n;
    for (var i = 0; i < rects.length; i++) {
      if (rects[i].inflate(4).contains(p)) {
        n = i;
        break;
      }
    }
    if (n != hot.value) {
      hot.value = n;
      if (n != null) HapticFeedback.selectionClick();
    }
  }

  void dispose() => hot.dispose();
}

class _OwnStoryMenu extends StatelessWidget {
  const _OwnStoryMenu({
    required this.circleRect,
    required this.items,
    required this.ctl,
    required this.circle,
  });

  final Rect circleRect;
  final List<_MenuItem> items;
  final _MenuCtl ctl;
  final Widget circle;

  @override
  Widget build(BuildContext context) {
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
        // الدائرة نفسها ضمن التركيز (واضحة فوق الضباب)، بلا +
        Positioned.fromRect(
          rect: circleRect,
          child: IgnorePointer(child: circle),
        ),
        for (var i = 0; i < items.length; i++)
          Positioned.fromRect(
            rect: ctl.rects[i],
            child: ValueListenableBuilder<int?>(
              valueListenable: ctl.hot,
              builder: (_, h, __) => AnimatedScale(
                scale: h == i ? 1.08 : 1.0,
                duration: const Duration(milliseconds: 120),
                curve: Curves.easeOut,
                child: _OptionChip(
                  item: items[i],
                  hot: h == i,
                  onTap: () {
                    Navigator.of(context).pop();
                    items[i].onTap();
                  },
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// نفس شكل شريحة الخصوصية في صفحة إنشاء المنشور.
class _OptionChip extends StatelessWidget {
  const _OptionChip({
    required this.item,
    required this.onTap,
    this.hot = false,
  });

  final _MenuItem item;
  final VoidCallback onTap;
  final bool hot;

  @override
  Widget build(BuildContext context) {
    final c = context.colors.primary;
    final surface = context.colors.surface;
    return Material(
      type: MaterialType.transparency,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Opacity(
          opacity: item.enabled ? 1 : 0.5,
          child: Container(
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: _chipPadH),
            decoration: BoxDecoration(
              color: hot
                  ? Color.alphaBlend(c.withAlpha(36), surface)
                  : surface,
              borderRadius: BorderRadius.circular(_chipH / 2),
              border: Border.all(color: c.withAlpha(hot ? 230 : 150)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppIcon(item.icon, size: _chipIcon, color: c),
                const SizedBox(width: _chipIconGap),
                Flexible(
                  child: Text(
                    item.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.textStyles.labelLarge?.copyWith(
                        color: c, fontSize: 12, fontWeight: FontWeight.w700),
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
