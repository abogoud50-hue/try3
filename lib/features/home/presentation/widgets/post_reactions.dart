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
  final void Function(String? reaction, int level) onReact;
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

  void _select(int i, int level) {
    final key = kReactions[i].key;
    _close();
    HapticFeedback.selectionClick();
    // نفس التفاعل بنفس الشدة يزيله، وبشدة مختلفة يغيّر الشدة فقط.
    final same = key == widget.post.myReaction && level == widget.post.myLevel;
    widget.onReact(same ? null : key, level);
    _pulse.value++;
  }

  void _double() {
    HapticFeedback.lightImpact();
    if (widget.post.myReaction != kQuickReaction) {
      widget.onReact(kQuickReaction, kDefaultLevel);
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
      _select(hot, c.level.value);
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
  final void Function(int index, int level) onSelect;
  final VoidCallback onClose;
  bool dragging;
  late OverlayEntry entry;

  final hot = ValueNotifier<int?>(null);
  final away = ValueNotifier<bool>(false);

  /// تقدّم شريط الشدة (٠..١) والمستوى الحالي (١..٣) للتفاعل الذي تحته الإصبع.
  final progress = ValueNotifier<double>(0);
  final level = ValueNotifier<int>(1);
  Timer? _timer;
  DateTime _since = DateTime.now();

  void dispose() {
    _timer?.cancel();
    image?.dispose();
    hot.dispose();
    away.dispose();
    progress.dispose();
    level.dispose();
    entry.dispose();
  }

  /// يحدّد التفاعل الذي تحته الإصبع ويبدأ ملء شريط الشدة من الصفر.
  void setHot(int? n) {
    if (n == hot.value) return;
    hot.value = n;
    _timer?.cancel();
    _timer = null;
    progress.value = 0;
    level.value = 1;
    if (n == null) return;
    HapticFeedback.selectionClick();
    _since = DateTime.now();
    _timer = Timer.periodic(const Duration(milliseconds: 30), (_) {
      final p = (DateTime.now().difference(_since).inMilliseconds / kLevelFullMs)
          .clamp(0.0, 1.0)
          .toDouble();
      final l = math.max(1, (p * 3).ceil());
      if (l != level.value) {
        level.value = l;
        HapticFeedback.lightImpact();
      }
      progress.value = p;
    });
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
    setHot(n);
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
        ValueListenableBuilder<int?>(
          valueListenable: hot,
          builder: (_, h, __) {
            if (h == null) return const SizedBox.shrink();
            final color = kReactions[h].color;
            final cx = barRect.left + _kPadH + _kItem / 2 + h * (_kItem + _kGap);
            return Positioned(
              left: cx - 60,
              width: 120,
              top: math.max(8.0, barRect.top - 62),
              child: IgnorePointer(
                child: AnimatedBuilder(
                  animation: Listenable.merge([level, progress]),
                  builder: (_, __) => Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Material(
                        color: theme.colorScheme.surface,
                        elevation: 4,
                        shadowColor: Colors.black45,
                        borderRadius: BorderRadius.circular(12),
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
              ),
            );
          },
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
                            onDown: () => setHot(i),
                            onTap: () => onSelect(i, level.value),
                            onHoldEnd: () => onSelect(i, level.value),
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
      ],
    );
  }
}

class _BarItem extends StatelessWidget {
  const _BarItem({
    required this.index,
    required this.hot,
    required this.onDown,
    required this.onTap,
    required this.onHoldEnd,
  });

  final int index;
  final ValueNotifier<int?> hot;
  final VoidCallback onDown;
  final VoidCallback onTap;
  final VoidCallback onHoldEnd;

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
          onTapDown: (_) => onDown(),
          onTap: onTap,
          onLongPressEnd: (_) => onHoldEnd(),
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

/// زر «تفاعل» تحت المنشور: يفتح قائمة التفاعلات. إن كان لي تفاعل يظهر
/// شكله مكبّراً بلا خلفية ولا دائرة، ويتلوّن النص بلونه.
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
    final mine = reactionOf(widget.post.myReaction);
    final color = mine?.color ?? context.muted;
    // بحجم أبرز التفاعلات القديم (٢٦).
    const size = 26.0;

    return AnimatedBuilder(
      animation: _c,
      builder: (_, child) => Transform.scale(
          scale: 1 + 0.2 * math.sin(math.pi * _c.value), child: child),
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: _Scope.maybeOf(context)?.open,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: size,
                height: size,
                child: mine != null
                    ? ReactionIcon(mine, size: size)
                    : Icon(Icons.add_reaction_outlined,
                        size: size * 0.85, color: context.muted),
              ),
              const SizedBox(width: 8),
              Text(
                'تفاعل',
                style: context.textStyles.labelLarge?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// عدد التفاعلات ثم أكثر ٣ تفاعلات استخداماً، متراكبة جزئياً بلا خلفية.
/// العدد من جهة «تفاعل»، والأكثر استخداماً من جهة «تعليق»، والأقل بينهما.
/// الضغط عليها يفتح قائمة المتفاعلين.
class ReactionStack extends StatelessWidget {
  const ReactionStack({super.key, required this.post, this.size = 18});

  final Post post;
  final double size;

  @override
  Widget build(BuildContext context) {
    final ranked = post.rankedReactions;
    if (ranked.isEmpty) return const SizedBox.shrink();

    final shown = ranked.take(3).toList();
    final step = size * 0.62;
    final width = size + (shown.length - 1) * step;

    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: post.likes <= 0
          ? null
          : () {
              HapticFeedback.selectionClick();
              showLikersSheet(context, post.id);
            },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (post.likes > 0) ...[
              Text(
                compactCount(post.likes),
                style: context.textStyles.labelMedium?.copyWith(
                  color: context.muted,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 6),
            ],
            SizedBox(
              width: width,
              height: size,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  // الأقل استخداماً يُرسم أولاً فيعلوه الأكثر استخداماً،
                  // والأكثر استخداماً في الطرف الأقرب إلى «تعليق».
                  for (var i = shown.length - 1; i >= 0; i--)
                    if (reactionOf(shown[i]) != null)
                      PositionedDirectional(
                        start: (shown.length - 1 - i) * step,
                        child: ReactionIcon(reactionOf(shown[i])!, size: size),
                      ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
