import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

/// الضباب الموحّد لكل قوائم التطبيق. [t] من ٠ إلى ١ لحركة الظهور.
class AppFog extends StatelessWidget {
  const AppFog({super.key, this.t = 1});

  final double t;

  @override
  Widget build(BuildContext context) => BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 0.01 + 3 * t, sigmaY: 0.01 + 3 * t),
        child: SizedBox.expand(
          child: ColoredBox(
            color: Theme.of(context)
                .scaffoldBackgroundColor
                .withAlpha((90 * t).round()),
          ),
        ),
      );
}

/// ضباب بثقوب: المناطق داخل [holes] تبقى واضحة (تركيز) وما سواها ضبابي.
class AppFogHoles extends StatelessWidget {
  const AppFogHoles({super.key, required this.holes, this.t = 1});

  final List<RRect> holes;
  final double t;

  @override
  Widget build(BuildContext context) => ClipPath(
        clipper: _HolesClipper(holes),
        child: AppFog(t: t),
      );
}

class _HolesClipper extends CustomClipper<Path> {
  _HolesClipper(this.holes);

  final List<RRect> holes;

  @override
  Path getClip(Size size) {
    // فرق المستطيل الكامل عن اتحاد الثقوب: التداخل بين ثقبين لا يُعيد الضباب.
    var holesPath = Path();
    for (final h in holes) {
      holesPath = Path.combine(
          PathOperation.union, holesPath, Path()..addRRect(h));
    }
    return Path.combine(PathOperation.difference,
        Path()..addRect(Offset.zero & size), holesPath);
  }

  @override
  bool shouldReclip(_HolesClipper old) => !listEquals(old.holes, holes);
}
