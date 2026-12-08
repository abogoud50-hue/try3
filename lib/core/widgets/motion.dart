import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../../app_studio.dart';
import '../icons/app_icons.dart';
import 'elastic.dart';
import '../theme/theme_x.dart';

/// زر إرسال: السهم وحده يطير إلى الجانب ثم يعود من الجهة الأخرى.
class FlyingSendButton extends StatefulWidget {
  const FlyingSendButton(
      {super.key,
      required this.controller,
      required this.onPressed,
      this.color,
      this.size = 22});

  final TextEditingController controller;
  final VoidCallback? onPressed;
  final Color? color;
  final double size;

  @override
  State<FlyingSendButton> createState() => _FlyingSendButtonState();
}

class _FlyingSendButtonState extends State<FlyingSendButton>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 560));

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _c.duration = Duration(
        milliseconds:
            AppStudio.config.value.dbl('moTabMs').round().clamp(200, 1600));
    final dir = Directionality.of(context) == TextDirection.rtl ? -1.0 : 1.0;
    return IconButton(
      onPressed: widget.onPressed == null
          ? null
          : () {
              if (widget.controller.text.trim().isNotEmpty) _c.forward(from: 0);
              widget.onPressed!();
            },
      icon: AnimatedBuilder(
        animation: _c,
        builder: (_, child) {
          final v = _c.value;
          final out = v < 0.5;
          final t = out
              ? Curves.easeInCubic.transform(v * 2)
              : Curves.easeOutCubic.transform((v - 0.5) * 2);
          return Transform.translate(
            offset: Offset(dir * (out ? 30 * t : -18 * (1 - t)), 0),
            child: Opacity(opacity: out ? 1 - t : t, child: child),
          );
        },
        child: AppIcon(Icons.send_rounded, size: widget.size, color: widget.color),
      ),
    );
  }
}

/// هيكل تحميل لامع على شكل صفوف (صورة وسطران).
class SkeletonList extends StatefulWidget {
  const SkeletonList({super.key, this.rows = 5});

  final int rows;

  @override
  State<SkeletonList> createState() => _SkeletonListState();
}

class _SkeletonListState extends State<SkeletonList>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1300))
    ..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Widget _bar(double w) => Container(
        width: w,
        height: 12,
        decoration: BoxDecoration(
            color: Colors.white, borderRadius: BorderRadius.circular(6)),
      );

  @override
  Widget build(BuildContext context) {
    final base = context.colors.onSurface.withAlpha(22);
    final light = context.colors.onSurface.withAlpha(55);
    return AnimatedBuilder(
      animation: _c,
      builder: (_, child) => ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback: (r) => LinearGradient(
          colors: [base, light, base],
          begin: Alignment(1 - 4 * _c.value, 0),
          end: Alignment(3 - 4 * _c.value, 0),
        ).createShader(r),
        child: child,
      ),
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        child: Column(
          children: [
            for (var i = 0; i < widget.rows; i++)
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(children: [
                  const CircleAvatar(radius: 21, backgroundColor: Colors.white),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _bar(110),
                      const SizedBox(height: 10),
                      _bar(i.isEven ? 220 : 170),
                    ],
                  ),
                ]),
              ),
          ],
        ),
      ),
    );
  }
}

/// سحب العنصر نحو اليمين للرد، ثم يرتد إلى مكانه.
class SwipeToReply extends StatefulWidget {
  const SwipeToReply({super.key, required this.onReply, required this.child});

  final VoidCallback onReply;
  final Widget child;

  @override
  State<SwipeToReply> createState() => _SwipeToReplyState();
}

class _SwipeToReplyState extends State<SwipeToReply> {
  double _dx = 0;
  bool _dragging = false;

  void _end(bool reply) {
    if (reply && _dx > 55) widget.onReply();
    setState(() {
      _dx = 0;
      _dragging = false;
    });
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
        onHorizontalDragStart: (_) => _dragging = true,
        onHorizontalDragUpdate: (d) {
          final next = (_dx + d.delta.dx).clamp(0.0, 72.0).toDouble();
          if (_dx <= 55 && next > 55) HapticFeedback.selectionClick();
          setState(() => _dx = next);
        },
        onHorizontalDragEnd: (_) => _end(true),
        onHorizontalDragCancel: () => _end(false),
        child: Stack(children: [
          Positioned(
            left: 16,
            top: 0,
            bottom: 0,
            child: Opacity(
              opacity: (_dx / 55).clamp(0.0, 1.0).toDouble(),
              child: AppIcon(Icons.reply_rounded,
                  size: 20, color: context.colors.primary),
            ),
          ),
          AnimatedContainer(
            duration: Duration(milliseconds: _dragging ? 0 : 380),
            curve: ElasticCurve(2.6 * elasticStrength()),
            transform: Matrix4.translationValues(_dx, 0, 0),
            child: widget.child,
          ),
        ]),
      );
}

/// ينشر المظهر الجديد في دائرة تبدأ من زر التبديل.
class ThemeReveal extends StatefulWidget {
  const ThemeReveal({super.key, required this.child});

  final Widget child;

  static _ThemeRevealState? _state;

  static Future<void> run(Offset origin, VoidCallback apply) async {
    final s = _state;
    if (s == null) return apply();
    await s._run(origin, apply);
  }

  @override
  State<ThemeReveal> createState() => _ThemeRevealState();
}

class _ThemeRevealState extends State<ThemeReveal>
    with SingleTickerProviderStateMixin {
  final _key = GlobalKey();
  late final _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 650));
  ui.Image? _old;
  Offset _origin = Offset.zero;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    ThemeReveal._state = this;
  }

  @override
  void dispose() {
    if (ThemeReveal._state == this) ThemeReveal._state = null;
    _old?.dispose();
    _c.dispose();
    super.dispose();
  }

  Future<void> _run(Offset origin, VoidCallback apply) async {
    if (_busy) return;
    _busy = true;
    ui.Image? image;
    try {
      final ro = _key.currentContext!.findRenderObject()!
          as RenderRepaintBoundary;
      image = await ro.toImage(
          pixelRatio: MediaQuery.devicePixelRatioOf(context));
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _old = image;
      _origin = origin;
      _c.value = 0;
    });
    apply();
    if (image != null) await _c.forward();
    if (!mounted) return;
    setState(() => _old = null);
    WidgetsBinding.instance.addPostFrameCallback((_) => image?.dispose());
    _busy = false;
  }

  @override
  Widget build(BuildContext context) => Stack(
        textDirection: TextDirection.ltr,
        fit: StackFit.expand,
        children: [
          RepaintBoundary(key: _key, child: widget.child),
          if (_old != null)
            IgnorePointer(
              child: ClipPath(
                clipper: _Hole(_origin, _c),
                child: RawImage(image: _old, fit: BoxFit.fill),
              ),
            ),
        ],
      );
}

class _Hole extends CustomClipper<Path> {
  _Hole(this.origin, this.t) : super(reclip: t);

  final Offset origin;
  final Animation<double> t;

  @override
  Path getClip(Size size) {
    final far = Offset(math.max(origin.dx, size.width - origin.dx),
            math.max(origin.dy, size.height - origin.dy))
        .distance;
    return Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addOval(Rect.fromCircle(
          center: origin,
          radius: far * Curves.easeInOutCubic.transform(t.value)));
  }

  @override
  bool shouldReclip(_Hole old) => true;
}
