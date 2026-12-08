import 'dart:async';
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
import '../../../../core/widgets/app_fog.dart';

const double _kItem = 44;
const double _kGap = 6;
const double _kPadH = 10;
const double _kBarH = 60;
/// الفاصل بين القائمة وأسفل المنشور (ملاصقة للخط السفلي).
const double _kBarGap = 0;

/// يربط صف التفاعلات بمنطقة المنشور (فتح القائمة + النبض).
class _Scope extends InheritedWidget {
  const _Scope({
    required this.pulse,
    required this.open,
    required this.remove,
    required this.focus,
    required super.child,
  });

  final ValueNotifier<int> pulse;
  final VoidCallback open;

  /// إزالة تفاعلي.
  final VoidCallback remove;

  /// تركيز على المنشور وحده فوق ضباب (بلا قائمة تفاعلات).
  final VoidCallback focus;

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
  final void Function(String? reaction, int level) onReact;
  final Widget child;

  @override
  State<ReactionArea> createState() => _ReactionAreaState();
}

class _ReactionAreaState extends State<ReactionArea> {
  final _boundary = GlobalKey();
  final _textKey = GlobalKey();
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

  void _select(int i, int level) {
    final key = kReactions[i].key;
    _close();
    HapticFeedback.selectionClick();
    // نفس التفاعل بنفس الشدة يزيله، وبشدة مختلفة يغيّر الشدة فقط.
    final same = key == widget.post.myReaction && level == widget.post.myLevel;
    widget.onReact(same ? null : key, level);
    _pulse.value++;
  }

  void _remove() {
    HapticFeedback.selectionClick();
    widget.onReact(null, kDefaultLevel);
    _pulse.value++;
  }

  void _double() {
    HapticFeedback.lightImpact();
    if (widget.post.myReaction != kQuickReaction) {
      widget.onReact(kQuickReaction, kDefaultLevel);
    }
    _pulse.value++;
  }

  Future<void> _focus() async {
    final ro = _boundary.currentContext?.findRenderObject();
    if (_ctl != null || _lifted || ro is! RenderRepaintBoundary) return;
    final rect = ro.localToGlobal(Offset.zero) & ro.size;
    _lifted = true;
    final img =
        await ro.toImage(pixelRatio: MediaQuery.of(context).devicePixelRatio);
    if (!mounted) return img.dispose();
    setState(() {});
    HapticFeedback.mediumImpact();
    await showGeneralDialog<void>(
      context: context,
      useRootNavigator: true,
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 170),
      pageBuilder: (ctx, _, __) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => Navigator.pop(ctx),
        child: Stack(children: [
          Positioned.fill(
            child: const AppFog(),
          ),
          Positioned.fromRect(
              rect: rect, child: RawImage(image: img, fit: BoxFit.fill)),
        ]),
      ),
      transitionBuilder: (_, a, __, child) =>
          FadeTransition(opacity: a, child: child),
    );
    if (mounted) setState(() => _lifted = false);
    Future.delayed(const Duration(milliseconds: 300), img.dispose);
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
    final fl = c.floating.value;
    final hot = c.hot.value;
    if (c.cancelling && fl == null) {
      // سحب لأعلى بعد المرور على تفاعل: إلغاء بلا تفاعل.
      _close();
    } else if (fl != null) {
      // تفاعل عائم: يُثبَّت بالمستوى الذي بلغه.
      _select(fl, c.level.value);
    } else if (hot != null) {
      _select(hot, kDefaultLevel);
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
      remove: _remove,
      focus: _focus,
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
  final void Function(int index, int level) onSelect;
  final VoidCallback onClose;
  bool dragging;
  late OverlayEntry entry;

  final hot = ValueNotifier<int?>(null);
  final away = ValueNotifier<bool>(false);

  /// التفاعل العائم (خرج من القائمة بالسحب لأسفل) وموضع الإصبع.
  final floating = ValueNotifier<int?>(null);
  final floatPos = ValueNotifier<Offset>(Offset.zero);

  /// تقدّم المستوى (٠..١) والمستوى الحالي (١..٣) للتفاعل العائم فقط.
  final progress = ValueNotifier<double>(0);
  final level = ValueNotifier<int>(1);
  int? lastHot;

  /// مرّ الإصبع على تفاعل ثم ارتفع فوق القائمة: إلغاء بلا تفاعل عند الرفع.
  bool everHot = false;
  bool cancelling = false;
  Timer? _timer;
  DateTime _floatSince = DateTime.now();
  DateTime _bumpAt = DateTime.now();

  void dispose() {
    _timer?.cancel();
    image?.dispose();
    hot.dispose();
    away.dispose();
    floating.dispose();
    floatPos.dispose();
    progress.dispose();
    level.dispose();
    entry.dispose();
  }

  /// يحدّد التفاعل الذي تحته الإصبع داخل القائمة (يكبر مكانه فقط).
  void setHot(int? n) {
    if (n == hot.value) return;
    hot.value = n;
    if (n != null) HapticFeedback.selectionClick();
  }

  /// يُخرج التفاعل من القائمة ليطفو مع الإصبع، ويبدأ المستوى من «بالكاد».
  void _detach(Offset p) {
    final i = lastHot;
    if (i == null) return;
    setHot(null);
    floating.value = i;
    floatPos.value = p;
    progress.value = 0;
    level.value = 1;
    _floatSince = DateTime.now();
    _bumpAt = _floatSince;
    HapticFeedback.mediumImpact();
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(milliseconds: 30), (_) {
      final pr = (DateTime.now().difference(_floatSince).inMilliseconds /
              kLevelFullMs)
          .clamp(0.0, 1.0)
          .toDouble();
      final l = math.max(1, (pr * 3).ceil());
      if (l != level.value) {
        level.value = l;
        _bumpAt = DateTime.now();
        HapticFeedback.lightImpact();
      }
      progress.value = pr;
    });
  }

  /// عودة الإصبع إلى القائمة: يرجع التفاعل ويُلغى المستوى.
  void _attach() {
    _timer?.cancel();
    _timer = null;
    floating.value = null;
    progress.value = 0;
    level.value = 1;
    setHot(lastHot);
  }

  void move(Offset p) {
    if (floating.value != null) {
      floatPos.value = p;
      if (p.dy < barRect.bottom + 12) _attach();
      return;
    }
    final r = barRect;
    final inX = p.dx > r.left - 12 && p.dx < r.right + 12;
    int? n;
    if (inX && p.dy > r.top - 44 && p.dy < r.bottom + 28) {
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
    if (n != null) {
      lastHot = n;
      everHot = true;
      cancelling = false;
    } else if (everHot && p.dy <= r.top - 44) {
      cancelling = true;
    }
    if (n == null && !(inX && p.dy >= r.bottom + 28)) lastHot = null;
    setHot(n);
    if (lastHot != null && inX && p.dy >= r.bottom + 28) {
      _detach(p);
      return;
    }
    away.value = cancelling || (n == null && (p - start).distance > 45);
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
              builder: (_, t, __) => AppFog(t: t),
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
                            index: i,
                            hot: hot,
                            floating: floating,
                            onDown: () => setHot(i),
                            onTap: () => onSelect(i, kDefaultLevel),
                            onHoldEnd: () => onSelect(i, kDefaultLevel),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        ValueListenableBuilder<int?>(
          valueListenable: floating,
          builder: (ctx, f, _) {
            if (f == null) return const SizedBox.shrink();
            final r = kReactions[f];
            final mq = MediaQuery.of(ctx);
            final from = Offset(
                barRect.left + _kPadH + _kItem / 2 + f * (_kItem + _kGap),
                barRect.center.dy);
            return Positioned.fill(
              child: IgnorePointer(
                child: AnimatedBuilder(
                  animation: Listenable.merge([floatPos, level, progress]),
                  builder: (_, __) {
                    final now = DateTime.now();
                    final e = Curves.easeOut.transform(
                        (now.difference(_floatSince).inMilliseconds / 180)
                            .clamp(0.0, 1.0)
                            .toDouble());
                    final target = Offset(
                      floatPos.value.dx
                          .clamp(30.0, mq.size.width - 30)
                          .toDouble(),
                      math.max(mq.padding.top + 60, floatPos.value.dy - 46),
                    );
                    final c = Offset.lerp(from, target, e)!;
                    final bump = (1 -
                            now.difference(_bumpAt).inMilliseconds / 260)
                        .clamp(0.0, 1.0)
                        .toDouble();
                    // يكبر قليلاً مع الزمن، وقفزة خفيفة عند كل مستوى جديد.
                    final sc = 1.2 + 0.4 * progress.value + 0.06 * bump * bump;
                    final icon = 30 * sc;
                    final dia = 44 * sc + 8 + level.value * 6;
                    final color = r.color;
                    return Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned(
                          left: c.dx - dia / 2,
                          top: c.dy - dia / 2,
                          width: dia,
                          height: dia,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: color.withAlpha(24),
                              border: Border.all(
                                  color: color.withAlpha(40 + 25 * level.value),
                                  width: 1.5),
                            ),
                          ),
                        ),
                        Positioned(
                          left: c.dx - icon / 2,
                          top: c.dy - icon / 2,
                          child: ReactionIcon(r, size: icon),
                        ),
                        Positioned(
                          left: c.dx - 60,
                          width: 120,
                          top: math.max(
                              mq.padding.top + 4, c.dy - dia / 2 - 44),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Material(
                                color: Theme.of(ctx).colorScheme.surface,
                                elevation: 3,
                                shadowColor: Colors.black38,
                                borderRadius: BorderRadius.circular(dsS),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 3),
                                  child: Text(
                                    kLevelNames[level.value - 1],
                                    style: TextStyle(
                                      color: color,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      decoration: TextDecoration.none,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 5),
                              LevelBar(
                                fill: progress.value * 3,
                                color: color,
                                segWidth: 26,
                                height: 5,
                              ),
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _BarItem extends StatelessWidget {
  const _BarItem({
    required this.index,
    required this.hot,
    required this.floating,
    required this.onDown,
    required this.onTap,
    required this.onHoldEnd,
  });

  final int index;
  final ValueNotifier<int?> hot;
  final ValueNotifier<int?> floating;
  final VoidCallback onDown;
  final VoidCallback onTap;
  final VoidCallback onHoldEnd;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([hot, floating]),
      builder: (_, __) {
        final h = hot.value;
        final isHot = h == index;
        final isFloat = floating.value == index;
        final other = h != null || floating.value != null;
        // يكبر مكانه ويتوسع حول نفسه فقط (بلا ارتفاع)؛ والجيران يتباعدون.
        final scale = isFloat ? 0.8 : (isHot ? 1.6 : (other ? 0.88 : 1.0));
        var dx = 0.0;
        if (h != null && !isHot) {
          final d = index - h;
          dx = d.sign * (d.abs() == 1 ? 20.0 : 12.0);
        }
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => onDown(),
          onTap: onTap,
          onLongPressEnd: (_) => onHoldEnd(),
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 120),
            opacity: isFloat ? 0.25 : 1,
            child: AnimatedSlide(
              duration: const Duration(milliseconds: 160),
              curve: Curves.easeOutBack,
              offset: Offset(dx / _kItem, 0),
              child: AnimatedScale(
                duration: const Duration(milliseconds: 160),
                curve: Curves.easeOutBack,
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
                                  color:
                                      kReactions[index].color.withAlpha(90),
                                  blurRadius: 14,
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
          ),
        );
      },
    );
  }
}

/// صف «تفاعل» تحت المنشور:
/// - إيموجي تفاعلي: ضغطة واحدة تزيله (وإن لم يكن لي تفاعل تفتح القائمة).
/// - كلمة «تفاعل» والعدد: ضغطة واحدة تعرض المتفاعلين.
/// الفراغ بين الكلمة والعدد = الفراغ بين العدد وزر «تعليق».
class ReactButton extends StatefulWidget {
  const ReactButton({super.key, required this.post, required this.iconSize});

  final Post post;
  final double iconSize;

  @override
  State<ReactButton> createState() => _ReactButtonState();
}

class _ReactButtonState extends State<ReactButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 680));
  ValueNotifier<int>? _pulse;

  /// نبضة واضحة: تنكمش قليلاً ثم تقفز ثم تستقر.
  static final Animatable<double> _pop = TweenSequence<double>([
    TweenSequenceItem(
        tween: Tween(begin: 1.0, end: 0.78)
            .chain(CurveTween(curve: Curves.easeOut)),
        weight: 14),
    TweenSequenceItem(
        tween: Tween(begin: 0.78, end: 1.42)
            .chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: 34),
    TweenSequenceItem(
        tween: Tween(begin: 1.42, end: 0.94)
            .chain(CurveTween(curve: Curves.easeInOut)),
        weight: 28),
    TweenSequenceItem(
        tween: Tween(begin: 0.94, end: 1.0)
            .chain(CurveTween(curve: Curves.easeOut)),
        weight: 24),
  ]);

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
    final scope = _Scope.maybeOf(context);
    final mine = reactionOf(widget.post.myReaction);
    final likes = widget.post.likes;
    final muted = context.muted;

    void showLikers() {
      if (likes <= 0) {
        scope?.open();
        return;
      }
      HapticFeedback.selectionClick();
      showLikersSheet(context, widget.post.id);
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(dsL),
          onTap: mine != null ? scope?.remove : scope?.open,
          child: Padding(
            padding: const EdgeInsetsDirectional.only(
                start: 12, end: 4, top: 6, bottom: 6),
            child: SizedBox(
              width: 32,
              height: 32,
              child: AnimatedBuilder(
                animation: _c,
                builder: (_, child) => Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.center,
                  children: [
                    // حلقة وشرارات تنتشر عند التفاعل.
                    if (mine != null && _c.isAnimating)
                      Positioned.fill(
                        child: CustomPaint(
                            painter: _BurstPainter(_c.value, mine.color)),
                      ),
                    Transform.scale(scale: _pop.evaluate(_c), child: child),
                  ],
                ),
                child: Center(
                  // تبديل ناعم بين أيقونة «أضف تفاعلاً» والإيموجي.
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 260),
                    switchInCurve: Curves.easeOutBack,
                    switchOutCurve: Curves.easeIn,
                    transitionBuilder: (w, a) => FadeTransition(
                      opacity: a,
                      child: ScaleTransition(scale: a, child: w),
                    ),
                    child: KeyedSubtree(
                      key: ValueKey(widget.post.myReaction ?? 'none'),
                      child: mine != null
                          // لون خفيف خلف الإيموجي فقط.
                          ? Container(
                              padding: const EdgeInsets.all(3),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: mine.color.withAlpha(40),
                              ),
                              child: ReactionIcon(mine, size: 26),
                            )
                          : Icon(Icons.add_reaction_outlined,
                              size: 24, color: muted),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        InkWell(
          borderRadius: BorderRadius.circular(dsL),
          onTap: showLikers,
          child: Padding(
            padding: const EdgeInsetsDirectional.only(
                start: 4, end: 8, top: 10, bottom: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'تفاعل',
                  style: context.textStyles.labelLarge?.copyWith(
                    color: muted,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (likes > 0) ...[
                  const SizedBox(width: 18),
                  Text(
                    compactCount(likes),
                    style: context.textStyles.labelMedium?.copyWith(
                      color: muted,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// أسفل المنشور بنصفين: جهة التفاعل وجهة التعليقات.
class PostFooter extends StatelessWidget {
  const PostFooter({
    super.key,
    required this.post,
    required this.react,
    required this.comment,
    required this.onComments,
  });

  final Post post;
  final Widget? react;
  final Widget? comment;
  final VoidCallback onComments;

  @override
  Widget build(BuildContext context) {
    final scope = _Scope.maybeOf(context);
    return Row(
      children: [
        GestureDetector(
            behavior: HitTestBehavior.opaque,
            // الضغط خارج الإيموجي: معاينة المتفاعلين. أما المزدوج والمطوّل
            // فتتولاهما منطقة المنشور كما كانا.
            onTap: react == null
                ? null
                : () => post.likes > 0
                    ? showLikersSheet(context, post.id)
                    : scope?.open(),
            child: Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: react,
            ),
        ),
        Expanded(
          child: comment == null
              ? const SizedBox()
              : RawGestureDetector(
                  behavior: HitTestBehavior.opaque,
                  gestures: {
                    TapGestureRecognizer: GestureRecognizerFactoryWithHandlers<
                            TapGestureRecognizer>(
                        TapGestureRecognizer.new, (r) => r.onTap = onComments),
                    DoubleTapGestureRecognizer:
                        GestureRecognizerFactoryWithHandlers<
                                DoubleTapGestureRecognizer>(
                            DoubleTapGestureRecognizer.new,
                            (r) => r.onDoubleTap = onComments),
                    // أقصر من مهلة منطقة المنشور (350) ليفوز عليها.
                    LongPressGestureRecognizer:
                        GestureRecognizerFactoryWithHandlers<
                                LongPressGestureRecognizer>(
                            () => LongPressGestureRecognizer(
                                duration: const Duration(milliseconds: 300)),
                            (r) => r.onLongPress = scope?.focus),
                  },
                  child: Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: comment),
                ),
        ),
      ],
    );
  }
}

/// حلقة ممتدة وست شرارات صغيرة حول أيقونة التفاعل لحظة الضغط.
class _BurstPainter extends CustomPainter {
  _BurstPainter(this.t, this.color);

  final double t;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (t <= 0 || t >= 1) return;
    final c = size.center(Offset.zero);
    final e = Curves.easeOutCubic.transform(t);
    final alpha = (255 * (1 - t) * 0.85).round().clamp(0, 255).toInt();
    canvas.drawCircle(
      c,
      10 + 18 * e,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3 * (1 - e) + 0.5
        ..color = color.withAlpha(alpha),
    );
    final dot = Paint()..color = color.withAlpha(alpha);
    for (var i = 0; i < 6; i++) {
      final a = i * math.pi / 3 + math.pi / 6;
      final d = 14 + 14 * e;
      canvas.drawCircle(
        c + Offset(math.cos(a) * d, math.sin(a) * d),
        2.4 * (1 - e) + 0.3,
        dot,
      );
    }
  }

  @override
  bool shouldRepaint(_BurstPainter o) => o.t != t || o.color != color;
}

/// حدود المنشور المحيط بهذا السياق بإحداثيات الشاشة (لتركيز خيارات المنشور).
Rect? enclosingPostRect(BuildContext context) {
  final s = context.findAncestorStateOfType<_ReactionAreaState>();
  return _rectOf(s?._boundary);
}

/// حدود نص المنشور (المغلّف بـ [PostTextAnchor]) بإحداثيات الشاشة.
Rect? enclosingTextRect(BuildContext context) {
  final s = context.findAncestorStateOfType<_ReactionAreaState>();
  return _rectOf(s?._textKey);
}

Rect? _rectOf(GlobalKey? key) {
  final ro = key?.currentContext?.findRenderObject();
  if (ro is! RenderBox || !ro.attached || !ro.hasSize) return null;
  return ro.localToGlobal(Offset.zero) & ro.size;
}

/// يغلّف نص المنشور ليُعرف موضعه عند التركيز على «نسخ».
class PostTextAnchor extends StatelessWidget {
  const PostTextAnchor({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final s = context.findAncestorStateOfType<_ReactionAreaState>();
    return KeyedSubtree(key: s?._textKey, child: child);
  }
}
