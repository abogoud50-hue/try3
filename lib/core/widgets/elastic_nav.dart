import 'package:flutter/material.dart';

import '../../app_studio.dart';
import 'elastic.dart';

/// حبّة تنقّل مطاطية: تتمدّد نحو القسم الجديد وتضيق وهي ممطوطة، ثم تتجاوز
/// الهدف قليلاً وترتدّ فوقه. القوة والمدّة والحجم من الاستوديو ← «الحركة».
class ElasticNav extends StatefulWidget {
  const ElasticNav(
      {required this.selected, required this.keys, required this.bar});

  final int selected;
  final List<GlobalKey> keys;
  final Widget bar;

  @override
  State<ElasticNav> createState() => _ElasticNavState();
}

class _ElasticNavState extends State<ElasticNav>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 620), value: 1);
  final _box = GlobalKey();
  Offset? _from;
  Offset? _to;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  // موضع أيقونة القسم المحدد بعد التخطيط (يصح مع العربية وأي ارتفاع).
  void _measure() {
    if (!mounted) return;
    final box = _box.currentContext?.findRenderObject() as RenderBox?;
    final icon = widget.keys[widget.selected].currentContext?.findRenderObject()
        as RenderBox?;
    if (box == null || icon == null || !icon.attached) return;
    final p =
        box.globalToLocal(icon.localToGlobal(icon.size.center(Offset.zero)));
    if (_to != null && (p - _to!).distance < 1) return;
    setState(() {
      _from = _to ?? p;
      _to = p;
    });
    _c.duration = Duration(
        milliseconds:
            AppStudio.config.value.dbl('moNavMs').round().clamp(200, 2000));
    _c.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
    final theme = Theme.of(context);
    final cfg = AppStudio.config.value;
    final pw = cfg.dbl('moNavPillW');
    final ph = cfg.dbl('moNavPillH');
    final k = elasticStrength();
    return Material(
      color: theme.navigationBarTheme.backgroundColor ??
          theme.colorScheme.surfaceContainer,
      child: Stack(key: _box, children: [
        if (_to != null)
          Positioned.fill(
            child: AnimatedBuilder(
              animation: _c,
              builder: (_, __) {
                final span = elasticSpan(_from!.dx, _to!.dx, _c.value, k);
                final h = ph * (1 - span.squash);
                final barW = (_box.currentContext?.size?.width) ?? 1e9;
                final l = (span.left - pw / 2).clamp(0.0, barW).toDouble();
                final r = (span.right + pw / 2).clamp(0.0, barW).toDouble();
                return Stack(children: [
                  Positioned(
                    left: l,
                    top: _to!.dy - h / 2,
                    width: r - l,
                    height: h,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: theme.navigationBarTheme.indicatorColor ??
                            theme.colorScheme.secondaryContainer,
                        borderRadius: BorderRadius.circular(h / 2),
                      ),
                    ),
                  ),
                ]);
              },
            ),
          ),
        widget.bar,
      ]),
    );
  }
}
