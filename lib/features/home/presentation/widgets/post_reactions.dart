import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../../../../core/reactions.dart';
import '../../../../core/theme/theme_x.dart';
import '../../../../core/utils/arabic_numbers.dart';
import '../../../../data/models/post.dart';
import 'likers_sheet.dart';

const double _kItem = 44;
const double _kGap = 6;
const double _kPadH = 10;
const double _kBarH = 60;
/// الفاصل بين القائمة وأسفل المنشور (ملاصقة للخط السفلي).
const double _kBarGap = 0;

/// يربط صف التفاعلات بمنطقة المنشور (فتح القائمة + النبض).
class _Scope extends InheritedWidget {
  const _Scope({required this.pulse, required this.open, required super.child});

  final ValueNotifier<int> pulse;
  final VoidCallback open;

  static _Scope? maybeOf(BuildContext c) =>
      c.dependOnInheritedWidgetOfExactType<_Scope>();

  @override
  bool updateShouldNotify(_Scope old) => false;
}

/// يغلّف المنشور كاملاً:
/// ضغط مطوّل ← قائمة التفاعلات (انزلاق ثم ترك للاختيار أو بعيداً للإلغاء)،
/// ضغط مزدوج ← القلب.
class ReactionArea extends StatefulWidget {
  const ReactionArea({
    super.key,
    required this.post,
    required this.onReact,
    required this.child,
  });

  final Post post;
  final ValueChanged<String?> onReact;
  final Widget child;

  @override
  State<ReactionArea> createState() => _ReactionAreaState();
}

class _ReactionAreaState extends State<ReactionArea> {
  final _boundary = GlobalKey();
  final _pulse = ValueNotifier<int>(0);
  _MenuCtl? _ctl;
  bool _lifted = false;
  bool _fingerDown = false;
  Offset _start = Offset.zero;

  @override
  void dispose() {
    final c = _ctl;
    if (c != null) {
      c.entry.remove();
      c.dispose();
    }
    _pulse.dispose();
    super.dispose();
  }

  Future<void> _open({required bool drag}) async {
    if (_ctl != null) return;
    final ro = _boundary.currentContext?.findRenderObject();
    if (ro is! RenderRepaintBoundary || !ro.hasSize) return;
    final rect = ro.localToGlobal(Offset.zero) & ro.size;
    final ratio = MediaQuery.of(context).devicePixelRatio;
    ui.Image? img;
    try {
      img = await ro.toImage(pixelRatio: ratio);
    } catch (_) {}
    if (!mounted || _ctl != null) {
      img?.dispose();
      return;
    }
    final mq = MediaQuery.of(context);
    final n = kReactions.length;
    final barW = n * _kItem + (n - 1) * _kGap + 2 * _kPadH;
    final maxTop = mq.size.height - mq.padding.bottom - _kBarH - 16;
    var shift = 0.0;
    if (rect.bottom + _kBarGap > maxTop) {
      shift = maxTop - (rect.bottom + _kBarGap);
      final minShift = (mq.padding.top + 8) - rect.top;
      if (shift < minShift) shift = minShift;
      if (shift > 0) shift = 0;
    }
    final card = rect.shift(Offset(0, shift));
    final ctl = _MenuCtl(
      image: img,
      cardRect: card,
      barRect: Rect.fromLTWH(
        (mq.size.width - barW) / 2,
        math.min(card.bottom + _kBarGap, maxTop),
        barW,
        _kBarH,
      ),
      start: _start,
      dragging: drag && _fingerDown,
      onSelect: _select,
      onClose: _close,
    );
    _ctl = ctl;
    ctl.entry = OverlayEntry(builder: ctl.build);
    Overlay.of(context, rootOverlay: true).insert(ctl.entry);
    setState(() => _lifted = true);
    HapticFeedback.mediumImpact();
    if (drag) ctl.move(_start);
  }

  void _close() {
    final c = _ctl;
    if (c == null) return;
    _ctl = null;
    c.entry.remove();
    WidgetsBinding.instance.addPostFrameCallback((_) => c.dispose());
    if (mounted) setState(() => _lifted = false);
  }

  void _select(int i) {
    final key = kReactions[i].key;
    _close();
    HapticFeedback.selectionClick();
    widget.onReact(key == widget.post.myReaction ? null : key);
    _pulse.value++;
  }

  void _double() {
    HapticFeedback.lightImpact();
    if (widget.post.myReaction != kQuickReaction) {
      widget.onReact(kQuickReaction);
    }
    _pulse.value++;
  }

  void _lpStart(LongPressStartDetails d) {
    _fingerDown = true;
    _start = d.globalPosition;
    _open(drag: true);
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
    // رُفع الإصبع دون تحريك: تبقى القائمة مفتوحة ليُضغط على أيقونة.
  }

  void _lpCancel() {
    _fingerDown = false;
    if (_ctl?.dragging ?? false) _close();
  }

  @override
  Widget build(BuildContext context) {
    return _Scope(
      pulse: _pulse,
      open: () => _open(drag: false),
      child: RawGestureDetector(
        behavior: HitTestBehavior.translucent,
        gestures: {
          LongPressGestureRecognizer:
              GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
            () => LongPressGestureRecognizer(
                duration: const Duration(milliseconds: 350)),
            (r) => r
              ..onLongPressStart = _lpStart
              ..onLongPressMoveUpdate = _lpMove
              ..onLongPressEnd = _lpEnd
              ..onLongPressCancel = _lpCancel,
          ),
          DoubleTapGestureRecognizer:
              GestureRecognizerFactoryWithHandlers<DoubleTapGestureRecognizer>(
            () => DoubleTapGestureRecognizer(),
            (r) => r.onDoubleTap = _double,
          ),
        },
        child: RepaintBoundary(
          key: _boundary,
          child: Opacity(opacity: _lifted ? 0 : 1, child: widget.child),
        ),
      ),
    );
  }
}

/// حالة القائمة المفتوحة (تعيش في الـ Overlay).
class _MenuCtl {
  _MenuCtl({
    required this.image,
    required this.cardRect,
    required this.barRect,
    required this.start,
    required this.dragging,
    required this.onSelect,
    required this.onClose,
  });

  final ui.Image? image;
  final Rect cardRect;
  final Rect barRect;
  final Offset start;
  final void Function(int) onSelect;
  final VoidCallback onClose;
  bool dragging;
  late OverlayEntry entry;

  final hot = ValueNotifier<int?>(null);
  final away = ValueNotifier<bool>(false);

  void dispose() {
    image?.dispose();
    hot.dispose();
    away.dispose();
    entry.dispose();
  }

  void move(Offset p) {
    int? n;
    final r = barRect;
    if (p.dx > r.left - 12 &&
        p.dx < r.right + 12 &&
        p.dy > r.top - 44 &&
        p.dy < r.bottom + 64) {
      var best = double.infinity;
      for (var i = 0; i < kReactions.length; i++) {
        final cx = r.left + _kPadH + _kItem / 2 + i * (_kItem + _kGap);
        final d = (p.dx - cx).abs();
        if (d < best) {
          best = d;
          n = i;
        }
      }
    }
    if (n != hot.value) {
      hot.value = n;
      if (n != null) HapticFeedback.selectionClick();
    }
    away.value = n == null && (p - start).distance > 45;
  }

  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onClose,
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 200),
              builder: (_, t, __) => BackdropFilter(
                filter: ui.ImageFilter.blur(
                    sigmaX: 0.01 + 7 * t, sigmaY: 0.01 + 7 * t),
                child: ColoredBox(
                  color: theme.scaffoldBackgroundColor
                      .withAlpha((140 * t).round()),
                ),
              ),
            ),
          ),
        ),
        if (image != null)
          Positioned.fromRect(
            rect: cardRect,
            child: IgnorePointer(
              child: RawImage(image: image, fit: BoxFit.fill),
            ),
          ),
        Positioned.fromRect(
          rect: barRect,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutBack,
            builder: (_, t, child) => Opacity(
              opacity: t.clamp(0.0, 1.0).toDouble(),
              child: Transform.translate(
                offset: Offset(0, -10 * (1 - t)),
                child: Transform.scale(
                    scale: 0.8 + 0.2 * t, alignment: Alignment.topCenter, child: child),
              ),
            ),
            child: ValueListenableBuilder<bool>(
              valueListenable: away,
              builder: (_, a, child) => AnimatedOpacity(
                opacity: a ? 0.5 : 1,
                duration: const Duration(milliseconds: 120),
                child: child,
              ),
              child: Material(
                color: theme.colorScheme.surface,
                elevation: 12,
                shadowColor: Colors.black54,
                shape: const StadiumBorder(),
                child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: _kPadH),
                    child: Row(
                      children: [
                        for (var i = 0; i < kReactions.length; i++) ...[
                          if (i > 0) const SizedBox(width: _kGap),
                          _BarItem(
                              index: i, hot: hot, onTap: () => onSelect(i)),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _BarItem extends StatelessWidget {
  const _BarItem({required this.index, required this.hot, required this.onTap});

  final int index;
  final ValueNotifier<int?> hot;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int?>(
      valueListenable: hot,
      builder: (_, h, __) {
        final isHot = h == index;
        final scale = isHot ? 1.75 : (h == null ? 1.0 : 0.82);
        var dx = 0.0;
        if (h != null && !isHot) {
          final d = index - h;
          dx = d.sign * (d.abs() == 1 ? 24.0 : 14.0);
        }
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: AnimatedSlide(
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOutBack,
            offset: Offset(dx / _kItem, isHot ? -6 / _kItem : 0),
            child: AnimatedScale(
              duration: const Duration(milliseconds: 160),
              curve: Curves.easeOutBack,
              alignment: Alignment.bottomCenter,
              scale: scale,
              child: SizedBox(
                width: _kItem,
                height: _kItem,
                child: Center(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      boxShadow: isHot
                          ? [
                              BoxShadow(
                                color: kReactions[index].color.withAlpha(120),
                                blurRadius: 16,
                                spreadRadius: 1,
                              ),
                            ]
                          : const [],
                    ),
                    child: ReactionIcon(kReactions[index], size: 30),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// مكان التفاعل تحت المنشور.
///
/// • لا تفاعلات بعد: زر «تفاعل» يفتح قائمة الإيموجي بضغطة.
/// • توجد تفاعلات: أيقونة بشكل كبسولة تضم حتى ٣ إيموجي متراكبة جزئياً، تبدأ
///   بتفاعلي أنا (إن وُجد) ويُلوَّن به إطار الكبسولة، ثم الأكثر استخداماً.
///   إن زادت الأنواع عن ٣ يظهر «+عدد» داخل الكبسولة. العدد الكلي خارجها
///   من جهة التعليق.
///   ضغطة واحدة ← قائمة المتفاعلين، وضغط مطوّل ← قائمة الإيموجي
///   (تلتقطه ReactionArea لأن الكبسولة داخل المنشور).
class ReactionPill extends StatefulWidget {
  const ReactionPill({super.key, required this.post, required this.iconSize});

  final Post post;
  final double iconSize;

  @override
  State<ReactionPill> createState() => _ReactionPillState();
}

class _ReactionPillState extends State<ReactionPill>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 480));
  ValueNotifier<int>? _pulse;

  void _go() => _c.forward(from: 0);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final p = _Scope.maybeOf(context)?.pulse;
    if (p != _pulse) {
      _pulse?.removeListener(_go);
      _pulse = p;
      p?.addListener(_go);
    }
  }

  @override
  void dispose() {
    _pulse?.removeListener(_go);
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.post;
    final mine = reactionOf(p.myReaction);

    // تفاعلي أولاً ثم الباقي حسب الاستخدام.
    final ranked = [...p.rankedReactions];
    if (mine != null) {
      ranked.remove(mine.key);
      ranked.insert(0, mine.key);
    }

    final Widget child;
    if (ranked.isEmpty) {
      final size = math.max(widget.iconSize * 1.4, 28.0);
      child = InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: _Scope.maybeOf(context)?.open,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.add_reaction_outlined, size: size, color: context.muted),
              const SizedBox(width: 8),
              Text(
                'تفاعل',
                style: context.textStyles.labelLarge?.copyWith(
                  color: context.muted,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      );
    } else {
      const size = 26.0;
      const step = 16.0;
      final shown = ranked.take(3).toList();
      var extra = 0;
      for (final k in ranked.skip(3)) {
        extra += p.reactions[k] ?? 0;
      }
      final w = size + (shown.length - 1) * step + (extra > 0 ? 32 : 0);
      final tint = mine?.color;
      final color = tint ?? context.muted;

      final pill = Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: tint != null
              ? tint.withAlpha(34)
              : context.colors.onSurface.withAlpha(10),
          borderRadius: BorderRadius.circular(30),
          border: Border.all(
            color: tint != null ? tint.withAlpha(150) : context.hairline,
            width: tint != null ? 1.5 : 1,
          ),
        ),
        child: SizedBox(
          width: w,
          height: size,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // الأول (الأمامي) يُرسم أخيراً فيعلو الباقي.
              for (var i = shown.length - 1; i >= 0; i--)
                if (reactionOf(shown[i]) != null)
                  PositionedDirectional(
                    start: i * step,
                    child: ReactionIcon(reactionOf(shown[i])!, size: size),
                  ),
              if (extra > 0)
                PositionedDirectional(
                  start: (shown.length - 1) * step + size + 4,
                  top: 0,
                  bottom: 0,
                  child: Center(
                    child: Text(
                      '+${compactCount(extra)}',
                      style: context.textStyles.labelSmall?.copyWith(
                        color: color,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );

      child = InkWell(
        borderRadius: BorderRadius.circular(30),
        onTap: p.likes <= 0
            ? _Scope.maybeOf(context)?.open
            : () {
                HapticFeedback.selectionClick();
                showLikersSheet(context, p.id);
              },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              pill,
              const SizedBox(width: 8),
              Text(
                compactCount(p.likes),
                style: context.textStyles.labelLarge?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 4),
            ],
          ),
        ),
      );
    }

    return AnimatedBuilder(
      animation: _c,
      builder: (_, c) => Transform.scale(
          scale: 1 + 0.2 * math.sin(math.pi * _c.value), child: c),
      child: child,
    );
  }
}
