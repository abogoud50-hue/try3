import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/icons/app_icons.dart';
import '../../../../core/reactions.dart';
import '../../../../core/theme/theme_x.dart';
import '../../../../core/utils/arabic_numbers.dart';

const double _kItem = 44;
const double _kGap = 6;
const double _kReach = 90;

/// قلب التعليق: فارغ حتى أتفاعل، وعند تفاعلي يظهر شكل تفاعلي مكانه، وبجانبه
/// من جهة زاوية الشاشة عدد التفاعلات. ضغطة: وضع/إزالة. ضغطتان سريعتان أو
/// ضغط مطوّل: قائمة التفاعلات الخمسة في صف مستقيم بجانب القلب مع ضباب خفيف
/// جداً (الضغط المطوّل يسمح بالسحب ثم الإفلات لاختيار تفاعل).
class CommentHeart extends StatefulWidget {
  const CommentHeart({
    super.key,
    required this.kind,
    required this.onTap,
    required this.onPick,
    this.count = 0,
    this.onUndoTap,
  });

  /// نوع تفاعلي الحالي أو null.
  final String? kind;

  /// عدد كل التفاعلات على التعليق (يُخفى إن كان صفراً).
  final int count;
  final VoidCallback onTap;

  /// تُستدعى عند الضغطة الثانية لإلغاء أثر الضغطة الأولى قبل فتح القائمة.
  final VoidCallback? onUndoTap;
  final void Function(String kind) onPick;

  @override
  State<CommentHeart> createState() => _CommentHeartState();
}

class _CommentHeartState extends State<CommentHeart> {
  final _box = GlobalKey();
  _CommentMenu? _menu;
  bool _fingerDown = false;
  Offset _start = Offset.zero;
  DateTime? _lastTap;

  @override
  void dispose() {
    final m = _menu;
    if (m != null) {
      m.entry.remove();
      m.dispose();
    }
    super.dispose();
  }

  Widget _icon() {
    final r = reactionOf(widget.kind);
    return r != null
        ? ReactionIcon(r, size: 20)
        : AppIcon(Icons.favorite_border_rounded, size: 18, color: context.muted);
  }

  void _open({required bool drag}) {
    if (_menu != null) return;
    final ro = _box.currentContext?.findRenderObject();
    if (ro is! RenderBox || !ro.attached) return;
    final rect = ro.localToGlobal(Offset.zero) & ro.size;
    final mq = MediaQuery.of(context);
    final menu = _CommentMenu(
      heartRect: rect,
      centers: _straight(rect, mq.size, mq.padding),
      start: _start,
      dragging: drag && _fingerDown,
      heart: _icon(),
      onSelect: _select,
      onClose: _close,
    );
    _menu = menu;
    menu.entry = OverlayEntry(builder: menu.build);
    Overlay.of(context, rootOverlay: true).insert(menu.entry);
    HapticFeedback.mediumImpact();
    if (drag) menu.move(_start);
  }

  void _close() {
    final m = _menu;
    if (m == null) return;
    _menu = null;
    m.entry.remove();
    WidgetsBinding.instance.addPostFrameCallback((_) => m.dispose());
  }

  void _select(int i) {
    _close();
    HapticFeedback.selectionClick();
    widget.onPick(kReactions[i].key);
  }

  void _tap() {
    final now = DateTime.now();
    final last = _lastTap;
    if (last != null && now.difference(last).inMilliseconds < 320) {
      // ضغطتان سريعتان: تُلغى الضغطة الأولى ثم تُفتح القائمة المستقيمة.
      _lastTap = null;
      widget.onUndoTap?.call();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _open(drag: false);
      });
      return;
    }
    _lastTap = now;
    widget.onTap();
  }

  void _lpStart(LongPressStartDetails d) {
    _fingerDown = true;
    _start = d.globalPosition;
    _open(drag: true);
  }

  void _lpEnd(LongPressEndDetails d) {
    _fingerDown = false;
    final m = _menu;
    if (m == null) return;
    m.dragging = false;
    final hot = m.hot.value;
    if (hot != null) {
      _select(hot);
    } else if ((d.globalPosition - m.start).distance > 45) {
      _close();
    }
    // رُفع الإصبع دون تحريك: تبقى القائمة مفتوحة ليُضغط على تفاعل.
  }

  void _lpCancel() {
    _fingerDown = false;
    if (_menu?.dragging ?? false) _close();
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.count;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _tap,
      onLongPressStart: _lpStart,
      onLongPressMoveUpdate: (d) => _menu?.move(d.globalPosition),
      onLongPressEnd: _lpEnd,
      onLongPressCancel: _lpCancel,
      child: SizedBox(
        width: 66,
        height: 38,
        child: Row(
          children: [
            // القلب أولاً، والعدد بعده من جهة زاوية الشاشة
            SizedBox(
              key: _box,
              width: 34,
              height: 38,
              child: Center(child: _icon()),
            ),
            SizedBox(
              width: 32,
              child: n > 0
                  ? Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          compactCount(n),
                          maxLines: 1,
                          style: context.textStyles.labelSmall?.copyWith(
                              color: context.muted,
                              fontWeight: FontWeight.w700),
                        ),
                      ),
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}

/// مراكز التفاعلات الخمسة في صف مستقيم بجانب القلب نحو منتصف الشاشة
/// (القلب أقرب تفاعل إليه).
List<Offset> _straight(Rect heart, Size screen, EdgeInsets pad) {
  final dir = heart.center.dx > screen.width / 2 ? -1.0 : 1.0;
  final n = kReactions.length;
  final first = heart.width / 2 + 8 + _kItem / 2;
  final step = _kItem + _kGap;
  var dx = 0.0;
  final lastEdge = heart.center.dx + dir * (first + (n - 1) * step);
  if (dir > 0 && lastEdge + _kItem / 2 > screen.width - 8) {
    dx = screen.width - 8 - (lastEdge + _kItem / 2);
  } else if (dir < 0 && lastEdge - _kItem / 2 < 8) {
    dx = 8 - (lastEdge - _kItem / 2);
  }
  final cy = heart.center.dy
      .clamp(pad.top + 8 + _kItem / 2,
          screen.height - pad.bottom - 8 - _kItem / 2)
      .toDouble();
  return [
    for (var k = 0; k < n; k++)
      Offset(heart.center.dx + dir * (first + k * step) + dx, cy),
  ];
}

class _CommentMenu {
  _CommentMenu({
    required this.heartRect,
    required this.centers,
    required this.start,
    required this.dragging,
    required this.heart,
    required this.onSelect,
    required this.onClose,
  });

  final Rect heartRect;
  final List<Offset> centers;
  final Offset start;
  final Widget heart;
  final void Function(int) onSelect;
  final VoidCallback onClose;
  bool dragging;
  late OverlayEntry entry;
  final hot = ValueNotifier<int?>(null);

  void dispose() {
    hot.dispose();
    entry.dispose();
  }

  /// التحكم من محيط الصف كله: يكفي أن يكون الإصبع ضمن [_kReach] فوقه أو تحته،
  /// ويُختار أقرب تفاعل أفقياً.
  int? _at(Offset p) {
    if ((p.dy - centers.first.dy).abs() > _kReach) return null;
    var best = (_kItem + _kGap) / 2 + 4;
    int? n;
    for (var i = 0; i < centers.length; i++) {
      final d = (centers[i].dx - p.dx).abs();
      if (d < best) {
        best = d;
        n = i;
      }
    }
    return n;
  }

  void move(Offset p) {
    final n = _at(p);
    if (n != hot.value) {
      hot.value = n;
      if (n != null) HapticFeedback.selectionClick();
    }
  }

  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Stack(
      children: [
        // ضباب خفيف جداً؛ لمسة خارج التفاعلات تغلق القائمة
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            // ضغطة أو سحب قرب الصف يختار، وبعيداً عنه يغلق.
            onTapUp: (d) {
              final i = _at(d.globalPosition);
              i == null ? onClose() : onSelect(i);
            },
            onPanStart: (d) => move(d.globalPosition),
            onPanUpdate: (d) => move(d.globalPosition),
            onPanEnd: (_) {
              final i = hot.value;
              if (i != null) onSelect(i);
            },
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 180),
              builder: (_, t, __) => BackdropFilter(
                filter: ui.ImageFilter.blur(
                    sigmaX: 0.01 + 2.2 * t, sigmaY: 0.01 + 2.2 * t),
                child: ColoredBox(
                  color: theme.scaffoldBackgroundColor
                      .withAlpha((60 * t).round()),
                ),
              ),
            ),
          ),
        ),
        // القلب نفسه ضمن التركيز (واضح فوق الضباب)
        Positioned.fromRect(
          rect: heartRect,
          child: IgnorePointer(child: Center(child: heart)),
        ),
        Positioned.fill(
          child: ValueListenableBuilder<int?>(
            valueListenable: hot,
            builder: (_, h, __) {
              final order = [
                for (var i = 0; i < centers.length; i++)
                  if (i != h) i,
                if (h != null) h,
              ];
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  for (final i in order)
                    Positioned(
                      key: ValueKey(i),
                      left: centers[i].dx - _kItem / 2,
                      top: centers[i].dy - _kItem / 2,
                      width: _kItem,
                      height: _kItem,
                      child: _ArcItem(
                        index: i,
                        isHot: h == i,
                        anyHot: h != null,
                        from: heartRect.center - centers[i],
                        surface: theme.colorScheme.surface,
                        onTap: () => onSelect(i),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

class _ArcItem extends StatelessWidget {
  const _ArcItem({
    required this.index,
    required this.isHot,
    required this.anyHot,
    required this.from,
    required this.surface,
    required this.onTap,
  });

  final int index;
  final bool isHot;
  final bool anyHot;
  final Offset from;
  final Color surface;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final r = kReactions[index];
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 200 + index * 25),
      curve: Curves.easeOutBack,
      builder: (_, t, child) => Opacity(
        opacity: t.clamp(0.0, 1.0).toDouble(),
        child: Transform.translate(
          offset: from * (1 - t),
          child: Transform.scale(scale: 0.5 + 0.5 * t, child: child),
        ),
      ),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedScale(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          scale: isHot ? 1.4 : (anyHot ? 0.92 : 1.0),
          child: Container(
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: surface,
              boxShadow: [
                BoxShadow(
                  color: isHot ? r.color.withAlpha(120) : Colors.black26,
                  blurRadius: isHot ? 16 : 8,
                  spreadRadius: isHot ? 1 : 0,
                ),
              ],
            ),
            child: ReactionIcon(r, size: 28),
          ),
        ),
      ),
    );
  }
}
