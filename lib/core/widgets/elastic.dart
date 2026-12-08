import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app_studio.dart';
import '../theme/theme_x.dart';

// ============================================================
//  الحبّة المطاطية — هوية الحركة الموحّدة
//  تُستعمل في: التنقل بين الأقسام، تبويبات الملف الشخصي (الكل / الصور)،
//  ومعاينة المتفاعلين. قوة المطاطية ومدّتها من الاستوديو ← تبويب «الحركة».
// ============================================================

/// منحنى ارتداد: يتجاوز الهدف قليلاً ثم يعود إليه (مطّاط).
class ElasticCurve extends Curve {
  const ElasticCurve(this.s);

  /// قوة التجاوز (1.7 ≈ تجاوز 10٪، 2.6 ≈ 17٪، 4 ≈ 29٪).
  final double s;

  @override
  double transformInternal(double t) {
    final u = t - 1;
    return u * u * ((s + 1) * u + s) + 1;
  }
}

/// قوة المطاطية الحالية من الاستوديو (0.4 – 2.2).
double elasticStrength() =>
    AppStudio.config.value.dbl('moElastic').clamp(0.4, 2.2).toDouble();

/// امتداد الحبّة بين نقطتين أثناء الحركة: الطرف المتقدّم يسبق والمتأخر يلحق
/// به فتتمدّد، ثم ينكمشان فوق الهدف مع ارتداد.
class ElasticSpan {
  const ElasticSpan(this.lead, this.tail, this.squash);

  /// موضع الطرف المتقدّم والمتأخر (قد يتجاوز الهدف لحظياً).
  final double lead, tail;

  /// مقدار تضيّق ارتفاع الحبّة وهي ممطوطة (0 – 0.35).
  final double squash;

  double get left => math.min(lead, tail);
  double get right => math.max(lead, tail);
}

ElasticSpan elasticSpan(double a, double b, double t, double k) {
  final s = 2.6 * k;
  final delay = (0.14 * k).clamp(0.08, 0.26).toDouble();
  final lt = t.clamp(0.0, 1.0).toDouble();
  final tt = ((lt - delay) / (1 - delay)).clamp(0.0, 1.0).toDouble();
  final lead = a + (b - a) * ElasticCurve(s).transform(lt);
  final tail = a + (b - a) * ElasticCurve(s * 0.85).transform(tt);
  final stretch = ((lead - tail).abs() / 90).clamp(0.0, 1.0).toDouble();
  return ElasticSpan(lead, tail, stretch * 0.28 * math.min(k, 1.5));
}

/// شريط تبويبات برسم الحبّة المطاطية. بلا حالة: يُعطى (من، إلى، t) من الخارج
/// فيصلح للتحريك بالزمن (الملف الشخصي) أو بالسحب (المتفاعلون).
class ElasticTabBar extends StatelessWidget {
  const ElasticTabBar({
    super.key,
    required this.count,
    required this.from,
    required this.to,
    required this.t,
    required this.labels,
    required this.onTap,
    this.pillWidth,
    this.maxPillWidth,
    this.track = true,
    this.height = 44,
    this.margin = const EdgeInsets.symmetric(horizontal: 16),
    this.fontSize,
  });

  final int count, from, to;
  final double t;
  final List<Widget> labels;
  final ValueChanged<int> onTap;

  /// عرض ثابت للحبّة (تلتصق الكلمات بطرفي الشريط). null = عرض الخانة.
  final double? pillWidth;
  final double? maxPillWidth;

  /// خلفية الشريط خلف الحبّة.
  final bool track;
  final double height;
  final EdgeInsetsGeometry margin;
  final double? fontSize;

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final cur = (t < 0.5 ? from : to).clamp(0, count - 1).toInt();
    final size = fontSize ?? (count > 2 ? 13.0 : 15.0);

    Widget slot(Widget child, {bool expand = false}) {
      if (pillWidth != null) return SizedBox(width: pillWidth, child: child);
      return expand ? Expanded(child: child) : child;
    }

    final inner = Stack(
      children: [
        Positioned.fill(
          child: CustomPaint(
            painter: _ElasticPainter(
              from: from,
              to: to,
              t: t,
              count: count,
              rtl: rtl,
              color: context.colors.primary,
              pillWidth: pillWidth,
              maxPillWidth: maxPillWidth,
              k: elasticStrength(),
            ),
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (var i = 0; i < count; i++)
              slot(
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onTap(i),
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: DefaultTextStyle.merge(
                        style: TextStyle(
                          fontSize: size,
                          fontWeight: FontWeight.w800,
                          color: cur == i
                              ? context.colors.onPrimary
                              : context.muted,
                        ),
                        child: labels[i],
                      ),
                    ),
                  ),
                ),
                expand: true,
              ),
          ],
        ),
      ],
    );

    if (!track) return SizedBox(height: height, child: inner);
    return Container(
      height: height,
      margin: margin,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: context.colors.onSurface.withAlpha(16),
        borderRadius: BorderRadius.circular(height / 2),
      ),
      child: inner,
    );
  }
}

class _ElasticPainter extends CustomPainter {
  _ElasticPainter({
    required this.from,
    required this.to,
    required this.t,
    required this.count,
    required this.rtl,
    required this.color,
    required this.pillWidth,
    required this.maxPillWidth,
    required this.k,
  });

  final int from, to, count;
  final double t, k;
  final bool rtl;
  final Color color;
  final double? pillWidth, maxPillWidth;

  @override
  void paint(Canvas canvas, Size size) {
    if (count == 0) return;
    final slotW = pillWidth ?? size.width / count;
    final pillW = math.min(slotW, maxPillWidth ?? double.infinity);
    double center(int i) {
      final c = count < 2
          ? size.width / 2
          : slotW / 2 + i * (size.width - slotW) / (count - 1);
      return rtl ? size.width - c : c;
    }

    final a = center(from.clamp(0, count - 1).toInt());
    final b = center(to.clamp(0, count - 1).toInt());
    final span = elasticSpan(a, b, from == to ? 1 : t, k);
    final baseH = size.height;
    final h = baseH * (1 - span.squash);
    // الحبّة تصدم بحافة الحاوية ولا تخرج منها: نقصّ الامتداد عند الحافة
    // وتزداد ضغطاً عموديّاً بمقدار ما اصطدمت.
    var left = span.left - pillW / 2;
    var right = span.right + pillW / 2;
    final hit = math.max(0.0, -left) + math.max(0.0, right - size.width);
    left = math.max(0.0, left);
    right = math.min(size.width, right);
    final hh = baseH * (1 - span.squash) * (1 - (hit / 60).clamp(0.0, 0.12));
    final rect = Rect.fromLTRB(left, (baseH - hh) / 2, right, (baseH + hh) / 2);
    final h2 = hh;
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(h2 / 2)),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_ElasticPainter o) =>
      o.t != t ||
      o.from != from ||
      o.to != to ||
      o.color != color ||
      o.k != k ||
      o.count != count ||
      o.rtl != rtl;
}

/// تبويبات مطاطية يقودها الفهرس (الملف الشخصي): عند تغيّر [index] تتحرك
/// الحبّة من التبويب السابق إلى الجديد بمدّة ومطاطية الاستوديو.
class ElasticTabsBar extends StatefulWidget {
  const ElasticTabsBar({
    super.key,
    required this.index,
    required this.onChanged,
    required this.labels,
    this.pillWidth,
    this.track = true,
    this.height = 44,
    this.fontSize,
  });

  final int index;
  final ValueChanged<int> onChanged;
  final List<Widget> labels;
  final double? pillWidth;
  final bool track;
  final double height;
  final double? fontSize;

  @override
  State<ElasticTabsBar> createState() => _ElasticTabsBarState();
}

class _ElasticTabsBarState extends State<ElasticTabsBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 560),
    value: 1,
  );
  late int _from = widget.index;
  late int _to = widget.index;

  @override
  void didUpdateWidget(ElasticTabsBar old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index) {
      _from = _to;
      _to = widget.index;
      _c.duration = Duration(
          milliseconds:
              AppStudio.config.value.dbl('moTabMs').round().clamp(200, 1600));
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (context, _) => ElasticTabBar(
          count: widget.labels.length,
          from: _from,
          to: _to,
          t: _c.value,
          labels: widget.labels,
          onTap: widget.onChanged,
          pillWidth: widget.pillWidth,
          track: widget.track,
          height: widget.height,
          fontSize: widget.fontSize,
        ),
      );
}

/// تبويبات مطاطية يقودها TabController (تتبع السحب والضغط معاً).
class ElasticControllerTabs extends StatelessWidget {
  const ElasticControllerTabs({
    super.key,
    required this.controller,
    required this.labels,
    this.track = true,
    this.height = 44,
    this.maxPillWidth,
    this.fontSize,
    this.margin = const EdgeInsets.symmetric(horizontal: 16),
  });

  final TabController controller;
  final List<Widget> labels;
  final bool track;
  final double height;
  final double? maxPillWidth, fontSize;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    final n = labels.length;
    return AnimatedBuilder(
      animation: controller.animation!,
      builder: (context, _) {
        final p = controller.animation!.value;
        final int from, to;
        if (controller.indexIsChanging) {
          from = controller.previousIndex;
          to = controller.index;
        } else {
          from = controller.index;
          to = from + (p >= from ? 1 : -1);
        }
        final t =
            from == to ? 0.0 : ((p - from) / (to - from)).clamp(0.0, 1.0);
        return ElasticTabBar(
          count: n,
          from: from.clamp(0, n - 1).toInt(),
          to: to.clamp(0, n - 1).toInt(),
          t: t.toDouble(),
          labels: labels,
          track: track,
          height: height,
          maxPillWidth: maxPillWidth,
          fontSize: fontSize,
          margin: margin,
          onTap: (i) => controller.animateTo(i,
              duration: Duration(
                  milliseconds: AppStudio.config.value
                      .dbl('moTabMs')
                      .round()
                      .clamp(200, 1600)),
              curve: Curves.linear),
        );
      },
    );
  }
}
