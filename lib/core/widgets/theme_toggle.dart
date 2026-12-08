import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app_studio.dart';
import '../theme/theme_controller.dart';
import '../icons/app_icons.dart';
import 'motion.dart';

/// زر تبديل المظهر (فاتح ☀️ / داكن 🌙) بحركة سلسة.
/// كل مظهره (النمط، الحجم، ألوان الشمس والقمر والخلفية) يأتي من
/// استوديو التخصيص ← تبويب «الشريط العلوي».
class ThemeToggle extends StatefulWidget {
  const ThemeToggle({super.key, required this.cfg});

  final AppCfg cfg;

  @override
  State<ThemeToggle> createState() => _ThemeToggleState();
}

class _ThemeToggleState extends State<ThemeToggle>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
  );
  double? _target;

  void _go(double t) {
    if (_target == t) return;
    if (_target == null) {
      _c.value = t; // أول عرض: بلا حركة
    } else {
      _c.animateTo(t, curve: Curves.easeInOutCubic);
    }
    _target = t;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final dark = Theme.of(context).brightness == Brightness.dark;
    _go(dark ? 1.0 : 0.0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _toggle() {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final box = context.findRenderObject()! as RenderBox;
    ThemeReveal.run(box.localToGlobal(box.size.center(Offset.zero)),
        () => ThemeController.set(dark ? ThemeMode.light : ThemeMode.dark));
  }

  @override
  Widget build(BuildContext context) {
    final cfg = widget.cfg;
    final scale = cfg.dbl('themeScale');
    final pill = cfg.str('themeStyle') != 'icon';
    final sun = cfg.uiColor('sunColor');
    final moon = cfg.uiColor('moonColor');
    final day = cfg.uiColor('dayTrack');
    final night = cfg.uiColor('nightTrack');
    final rtl = Directionality.of(context) == TextDirection.rtl;

    final Widget face = pill
        ? AnimatedBuilder(
            animation: _c,
            builder: (_, __) => CustomPaint(
              size: Size(58 * scale, 30 * scale),
              painter: _TogglePainter(
                t: _c.value,
                rtl: rtl,
                sun: sun,
                moon: moon,
                day: day,
                night: night,
              ),
            ),
          )
        : AnimatedBuilder(
            animation: _c,
            builder: (_, __) {
              final dark = _c.value > 0.5;
              return Transform.rotate(
                angle: _c.value * math.pi,
                child: AppIcon(
                  dark ? Icons.dark_mode_rounded : Icons.light_mode_rounded,
                  size: 26 * scale,
                  color: dark ? moon : sun,
                ),
              );
            },
          );

    return Semantics(
      button: true,
      label: 'تبديل المظهر',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _toggle,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          child: face,
        ),
      ),
    );
  }
}

Color _a(Color c, double o) =>
    c.withAlpha((o.clamp(0.0, 1.0) * 255).round());

class _TogglePainter extends CustomPainter {
  _TogglePainter({
    required this.t,
    required this.rtl,
    required this.sun,
    required this.moon,
    required this.day,
    required this.night,
  });

  final double t; // 0 = نهار (شمس)، 1 = ليل (قمر)
  final bool rtl;
  final Color sun, moon, day, night;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // نرسم دائماً كأن الاتجاه LTR، ثم نعكس اللوحة في الواجهات العربية.
    if (rtl) {
      canvas.translate(w, 0);
      canvas.scale(-1, 1);
    }

    final track = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(h / 2),
    );

    // خلفية متدرّجة: سماء نهارية ↔ سماء ليلية
    final c1 = Color.lerp(day, night, t)!;
    final c2 = Color.lerp(
      Color.lerp(day, Colors.white, 0.45),
      Color.lerp(night, Colors.black, 0.3),
      t,
    )!;
    canvas.drawRRect(
      track,
      Paint()
        ..shader = LinearGradient(colors: [c1, c2])
            .createShader(Offset.zero & size),
    );

    canvas.save();
    canvas.clipRRect(track);

    // سحب (نهاراً) تنزلق إلى الجانب وتتلاشى
    final cloud = Paint()..color = _a(Colors.white, 0.92 * (1 - t));
    final dx = t * w * 0.14;
    canvas.drawCircle(Offset(w * 0.60 + dx, h * 0.64), h * 0.15, cloud);
    canvas.drawCircle(Offset(w * 0.72 + dx, h * 0.54), h * 0.19, cloud);
    canvas.drawCircle(Offset(w * 0.85 + dx, h * 0.65), h * 0.14, cloud);
    canvas.drawRRect(
      RRect.fromLTRBR(w * 0.57 + dx, h * 0.62, w * 0.90 + dx, h * 0.80,
          Radius.circular(h * 0.09)),
      cloud,
    );

    // نجوم (ليلاً) تظهر تدريجياً
    final star = Paint()..color = _a(Colors.white, 0.95 * t);
    final sx = -(1 - t) * w * 0.12;
    for (final s in const [
      [0.16, 0.30, 0.050],
      [0.30, 0.58, 0.038],
      [0.11, 0.70, 0.032],
      [0.40, 0.24, 0.036],
      [0.46, 0.74, 0.030],
    ]) {
      canvas.drawCircle(Offset(w * s[0] + sx, h * s[1]), h * s[2], star);
    }
    canvas.restore();

    // ===== الشمس ↔ القمر =====
    final pad = h * 0.1;
    final r = (h - pad * 2) / 2;
    final cx = pad + r + t * (w - pad * 2 - r * 2);
    final cy = h / 2;
    final br = r * (0.6 + 0.32 * t); // الجرم يكبر قليلاً عند التحول لقمر
    final center = Offset(cx, cy);

    // أشعة الشمس (تدور وتتلاشى)
    final ra = 1 - t;
    if (ra > 0.02) {
      final ray = Paint()
        ..color = _a(sun, ra)
        ..strokeWidth = h * 0.055
        ..strokeCap = StrokeCap.round;
      for (var i = 0; i < 8; i++) {
        final ang = i * math.pi / 4 + t * math.pi / 2;
        final d = Offset(math.cos(ang), math.sin(ang));
        canvas.drawLine(
          center + d * (br * 1.32),
          center + d * (br * (1.32 + 0.42 * ra)),
          ray,
        );
      }
    }

    // وهج خفيف خلف الجرم
    canvas.drawCircle(
      center,
      br * 1.15,
      Paint()
        ..color = _a(Color.lerp(sun, moon, t)!, 0.28)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );

    final body = Paint()..color = Color.lerp(sun, moon, t)!;
    final disc = Path()..addOval(Rect.fromCircle(center: center, radius: br));
    if (t < 0.03) {
      canvas.drawPath(disc, body);
    } else {
      // هلال: نقتطع دائرة تنمو من أعلى اليمين
      final bite = Path()
        ..addOval(Rect.fromCircle(
          center: center + Offset(br * 0.58 * t, -br * 0.42 * t),
          radius: br * 0.78 * t,
        ));
      canvas.drawPath(
        Path.combine(PathOperation.difference, disc, bite),
        body,
      );
      // فوهات صغيرة
      final crater = Paint()
        ..color = _a(Color.lerp(moon, Colors.black, 0.35)!, 0.30 * t);
      canvas.drawCircle(
          center + Offset(-br * 0.38, br * 0.22), br * 0.14, crater);
      canvas.drawCircle(
          center + Offset(-br * 0.02, br * 0.58), br * 0.09, crater);
    }

    // إطار رفيع
    canvas.drawRRect(
      track,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = _a(Colors.black, 0.12),
    );
  }

  @override
  bool shouldRepaint(_TogglePainter o) =>
      o.t != t ||
      o.rtl != rtl ||
      o.sun != sun ||
      o.moon != moon ||
      o.day != day ||
      o.night != night;
}
