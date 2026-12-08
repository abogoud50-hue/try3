import 'dart:ui' as ui;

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
