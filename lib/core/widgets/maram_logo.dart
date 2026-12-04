import 'package:flutter/material.dart';

import '../../app_studio.dart';

class MaramLogo extends StatelessWidget {
  const MaramLogo({
    super.key,
    this.size = 44,
    this.showWordmark = true,
    this.light = false,
  });

  final double size;
  final bool showWordmark;

  /// نسخة فاتحة للاستخدام فوق الخلفيات الملوّنة.
  final bool light;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<AppCfg>(
        valueListenable: AppStudio.config,
        builder: (context, cfg, _) => _build(cfg),
      );

  Widget _build(AppCfg cfg) {
    final name = cfg.appName.trim();
    final letter = name.isEmpty ? '' : String.fromCharCode(name.runes.first);
    final mark = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.32),
        gradient: light
            ? null
            : LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: [cfg.primary, cfg.secondary],
              ),
        color: light ? Colors.white : null,
        boxShadow: [
          BoxShadow(
            color: cfg.primary.withAlpha(light ? 60 : 90),
            blurRadius: size * 0.4,
            offset: Offset(0, size * 0.12),
          ),
        ],
      ),
      child: Text(
        letter,
        style: TextStyle(
          fontSize: size * 0.66,
          fontWeight: FontWeight.w900,
          height: 1,
          color: light ? cfg.primary : Colors.white,
        ),
      ),
    );

    if (!showWordmark) return mark;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        mark,
        SizedBox(width: size * 0.28),
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              cfg.appName,
              style: TextStyle(
                fontSize: size * 0.5,
                fontWeight: FontWeight.w900,
                height: 1.1,
                color: light ? Colors.white : null,
              ),
            ),
            Text(
              cfg.appNameEn,
              style: TextStyle(
                fontSize: size * 0.2,
                letterSpacing: size * 0.07,
                fontWeight: FontWeight.w700,
                height: 1.1,
                color: light ? Colors.white70 : cfg.primary,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
