import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/icons/app_icons.dart';
import '../../../../core/reactions.dart';
import '../../../../core/theme/theme_x.dart';

const double _kItem = 44;
const double _kRadius = 88;

/// قلب التعليق: فارغ دائماً حتى أتفاعل (بلا عدّاد). عند تفاعلي يظهر شكل
/// تفاعلي مكانه. ضغطة: وضع/إزالة. ضغط مطوّل: قائمة التفاعلات الخمسة على قوس
/// حول القلب مع ضباب خفيف جداً، وسحب ثم إفلات لاختيار تفاعل (بلا مستويات).
class CommentHeart extends StatefulWidget {
  const CommentHeart({
    super.key,
    required this.kind,
    required this.onTap,
    required this.onPick,
  });

  /// نوع تفاعلي الحالي أو null.
  final String? kind;
  final VoidCallback onTap;
  final void Function(String kind) onPick;

  @override
  State<CommentHeart> createState() => _CommentHeartState();
}

class _CommentHeartState extends State<CommentHeart> {
  final _box = GlobalKey();
  _CommentMenu? _menu;
  bool _fingerDown = false;
  Offset _start = Offset.zero;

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
      centers: _arc(rect, mq.size, mq.padding),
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
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      onLongPressStart: _lpStart,
      onLongPressMoveUpdate: (d) => _menu?.move(d.globalPosition),
      onLongPressEnd: _lpEnd,
      onLongPressCancel: _lpCancel,
      child: SizedBox(
        key: _box,
        width: 40,
        height: 36,
        child: Center(child: _icon()),
      ),
    );
  }
}

/// مراكز التفاعلات الخمسة على قوس حول القلب، مفتوح نحو منتصف الشاشة.
List<Offset> _arc(Rect heart, Size screen, EdgeInsets pad) {
  final dir = heart.center.dx > screen.width / 2 ? -1.0 : 1.0;
  final n = kReactions.length;
  final step = 2 * math.asin((_kItem / 2 + 3) / _kRadius);
  final c = heart.center;
  final pts = <Offset>[
    for (var k = 0; k < n; k++)
      Offset(
        c.dx + dir * _kRadius * math.cos((k - (n - 1) / 2) * step),
        c.dy + _kRadius * math.sin((k - (n - 1) / 2) * step),
      ),
  ];
  // إزاحة رأسية موحّدة إن خرج القوس عن الشاشة
  var minY = double.infinity, maxY = -double.infinity;
  for (final p in pts) {
    minY = math.min(minY, p.dy - _kItem / 2);
    maxY = math.max(maxY, p.dy + _kItem / 2);
  }
  var shift = 0.0;
  final top = pad.top + 8;
  final bottom = screen.height - pad.bottom - 8;
  if (minY < top) shift = top - minY;
  if (maxY + shift > bottom) shift = bottom - maxY;
  return [for (final p in pts) p.translate(0, shift)];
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

  void move(Offset p) {
    int? n;
    var best = 32.0;
    for (var i = 0; i < centers.length; i++) {
      final d = (centers[i] - p).distance;
      if (d < best) {
        best = d;
        n = i;
      }
    }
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
            onTap: onClose,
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
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOutBack,
          scale: isHot ? 1.5 : (anyHot ? 0.92 : 1.0),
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
