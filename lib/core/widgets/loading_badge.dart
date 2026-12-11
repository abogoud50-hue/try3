import 'package:flutter/material.dart';

/// شارة تحميل واضحة (دائرة دوّارة داخل قرص) تُستعمل بدل الفراغ أثناء التحميل.
class LoadingBadge extends StatelessWidget {
  const LoadingBadge({super.key, this.size = 36});

  final double size;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.24),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: cs.surface,
        boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 6)],
      ),
      child: CircularProgressIndicator(strokeWidth: size > 24 ? 2.8 : 2),
    );
  }
}

/// خلفية رمادية بشارة تحميل في المنتصف (لمكان صورة قيد التحميل).
class LoadingBox extends StatelessWidget {
  const LoadingBox({super.key, this.width, this.height, this.badge = 36});

  final double? width, height;
  final double badge;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: width,
        height: height,
        child: ColoredBox(
          color: Theme.of(context).colorScheme.onSurface.withAlpha(20),
          child: Center(child: LoadingBadge(size: badge)),
        ),
      );
}
