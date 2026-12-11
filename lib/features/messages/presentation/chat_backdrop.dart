import 'dart:math' as math;

import 'package:flutter/material.dart';

/// خلفية متحركة خفيفة لثيمات المحادثة (نجوم، فوانيس، فقاعات ضوء).
/// لا تستقبل لمساً ولا تؤثر على أداء القائمة (RepaintBoundary مستقل).
class ChatBackdrop extends StatefulWidget {
  const ChatBackdrop({super.key, required this.themeId, required this.accent});

  final String themeId;
  final Color accent;

  @override
  State<ChatBackdrop> createState() => _ChatBackdropState();
}

class _ChatBackdropState extends State<ChatBackdrop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(seconds: 24))
    ..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  String get _kind => switch (widget.themeId) {
        'night' => 'stars',
        'ramadan' => 'lanterns',
        'blue' => 'bokeh',
        'national' => 'sparks',
        _ => 'none',
      };

  @override
  Widget build(BuildContext context) {
    final kind = _kind;
    if (kind == 'none') return const SizedBox.shrink();
    return IgnorePointer(
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, __) => CustomPaint(
            size: Size.infinite,
            painter: _BackdropPainter(kind, _c.value, widget.accent),
          ),
        ),
      ),
    );
  }
}

class _BackdropPainter extends CustomPainter {
  _BackdropPainter(this.kind, this.t, this.accent);

  final String kind;
  final double t;
  final Color accent;

  static const _n = 34;

  @override
  void paint(Canvas canvas, Size size) {
    final rnd = math.Random(7);
    for (var i = 0; i < _n; i++) {
      final bx = rnd.nextDouble();
      final by = rnd.nextDouble();
      final sz = 0.5 + rnd.nextDouble();
      final ph = rnd.nextDouble();
      final sp = 0.4 + rnd.nextDouble() * 0.9;
      switch (kind) {
        case 'stars':
          final tw = 0.5 + 0.5 * math.sin((t * sp * 8 + ph) * math.pi * 2);
          final p = Paint()
            ..color = Colors.white.withOpacity(0.12 + 0.55 * tw);
          canvas.drawCircle(Offset(bx * size.width, by * size.height),
              0.8 + sz * 1.2 * tw, p);
        case 'lanterns':
          final y = size.height * (1.1 - ((t * sp + ph) % 1.0) * 1.25);
          final x = size.width * bx + math.sin((t * 6 + ph) * math.pi * 2) * 10;
          final w = 7.0 + sz * 5, h = w * 1.35;
          final glow = Paint()
            ..color = const Color(0xFFFFB84D).withOpacity(0.18)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
          canvas.drawCircle(Offset(x, y), w * 1.6, glow);
          final body = Paint()
            ..color = const Color(0xFFFFC76B).withOpacity(0.55);
          canvas.drawRRect(
              RRect.fromRectAndRadius(
                  Rect.fromCenter(center: Offset(x, y), width: w, height: h),
                  Radius.circular(w * 0.35)),
              body);
        case 'bokeh':
          final y = size.height * (1.05 - ((t * sp * 0.7 + ph) % 1.0) * 1.2);
          final x = size.width * bx + math.sin((t * 4 + ph) * math.pi * 2) * 14;
          final r = 6.0 + sz * 14;
          canvas.drawCircle(
              Offset(x, y),
              r,
              Paint()
                ..color = accent.withOpacity(0.10)
                ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));
        case 'sparks':
          final y = size.height * (1.05 - ((t * sp * 1.1 + ph) % 1.0) * 1.2);
          final x = size.width * bx;
          final a = 0.15 + 0.4 * (0.5 + 0.5 * math.sin((t * 10 + ph) * math.pi * 2));
          canvas.drawCircle(Offset(x, y), 1.2 + sz,
              Paint()..color = accent.withOpacity(a));
      }
    }
    // نجمة هابطة نادرة لثيم «سهر».
    if (kind == 'stars') {
      final k = (t * 3) % 1.0;
      if (k < 0.12) {
        final f = k / 0.12;
        final start = Offset(size.width * 0.85, size.height * 0.08);
        final p = start + Offset(-size.width * 0.5, size.height * 0.25) * f;
        canvas.drawLine(
            p,
            p + Offset(40, -20) * (1 - f),
            Paint()
              ..color = Colors.white.withOpacity(0.7 * (1 - f))
              ..strokeWidth = 1.6
              ..strokeCap = StrokeCap.round);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _BackdropPainter old) => old.t != t || old.kind != kind;
}
