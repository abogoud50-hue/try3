import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app_studio.dart';
import '../../data/models/app_notification.dart';
import '../theme/app_fonts.dart';
import 'elastic.dart';

// هوية «القطرة»: شكل واحد بألوان الوضع الحالي يتمدّد وينكمش ويلتحم.
const _spring = Cubic(0.5, 1.35, 0.4, 1);

double _clamp01(double v) => v.clamp(0.0, 1.0).toDouble();

/// زر المتابعة بألوان الوضع العامة.
///
/// عند الضغط: يتقلّص الزر إلى دائرة فيها «+» مدوّر لجزء من الثانية، ثم يتمدّد
/// مطاطياً ليصبح «أتابع» (وبالعكس عند إلغاء المتابعة). النصوص والنمط والمدّة
/// من الاستوديو ← «الحركة».
class DropFollowButton extends StatefulWidget {
  const DropFollowButton(
      {super.key,
      required this.following,
      required this.onTap,
      this.width = 92,
      this.height = 38});

  final bool following;
  final VoidCallback? onTap;
  final double width;
  final double height;

  @override
  State<DropFollowButton> createState() => _DropFollowButtonState();
}

class _DropFollowButtonState extends State<DropFollowButton>
    with SingleTickerProviderStateMixin {
  // مراحل الحركة (نسب من المدّة الكلية).
  static const _collapseEnd = 0.30; // الزر يتقلّص إلى دائرة
  static const _switchAt = 0.52; // نهاية بقاء الدائرة (+) وبدء التمدّد

  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
    value: 1,
  );
  late bool _from = widget.following;
  late bool _to = widget.following;

  @override
  void didUpdateWidget(DropFollowButton old) {
    super.didUpdateWidget(old);
    if (old.following != widget.following) {
      _from = old.following;
      _to = widget.following;
      _c.duration = Duration(
          milliseconds:
              AppStudio.config.value.dbl('moFollowMs').round().clamp(300, 2000));
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  /// (خلفية، كتابة، إطار) لكل حالة، من ألوان الوضع الحالي.
  (Color, Color, Color) _look(ColorScheme cs, AppCfg cfg, bool following) {
    if (!following) return (cs.primary, cs.onPrimary, Colors.transparent);
    switch (cfg.str('followStyle')) {
      case 'outline':
        return (Colors.transparent, cs.primary, cs.primary);
      case 'filled':
        return (cs.primary, cs.onPrimary, Colors.transparent);
      default:
        return (cs.primary.withAlpha(36), cs.primary, Colors.transparent);
    }
  }

  @override
  Widget build(BuildContext context) => StudioBuilder(builder: (context, cfg) {
        final cs = Theme.of(context).colorScheme;
        final k = elasticStrength();
        final w = widget.width, h = widget.height;
        final fromLook = _look(cs, cfg, _from);
        final toLook = _look(cs, cfg, _to);
        String label(bool f) =>
            f ? cfg.str('followingText') : cfg.str('followText');

        return Semantics(
          button: true,
          label: widget.following ? 'إلغاء المتابعة' : 'متابعة',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            child: SizedBox(
              width: w,
              height: h,
              child: AnimatedBuilder(
                animation: _c,
                builder: (context, _) {
                  final t = _c.value;
                  final collapse = Curves.easeInOutCubic
                      .transform(_clamp01(t / _collapseEnd));
                  final expand = ElasticCurve(2.4 * k)
                      .transform(_clamp01((t - _switchAt) / (1 - _switchAt)));
                  final width = t < _switchAt
                      ? w + (h - w) * collapse
                      : h + (w - h) * expand;

                  final labelOpacity = t < _switchAt
                      ? 1 - _clamp01(t / 0.14)
                      : _clamp01((t - 0.62) / 0.22);
                  final plusOpacity = t < _switchAt
                      ? _clamp01((t - 0.10) / 0.14)
                      : 1 - _clamp01((t - _switchAt) / 0.10);
                  final mix = Curves.easeInOut
                      .transform(_clamp01((t - 0.25) / (_switchAt - 0.25)));
                  final bg = Color.lerp(fromLook.$1, toLook.$1, mix)!;
                  final fg = Color.lerp(fromLook.$2, toLook.$2, mix)!;
                  final border = Color.lerp(fromLook.$3, toLook.$3, mix)!;
                  final text = label(t < _switchAt ? _from : _to);

                  return OverflowBox(
                    minWidth: 0,
                    maxWidth: w * 1.5,
                    minHeight: h,
                    maxHeight: h,
                    child: Container(
                      width: math.max(h, width),
                      height: h,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: bg,
                        borderRadius: BorderRadius.circular(h / 2),
                        border: Border.all(color: border, width: 1.5),
                      ),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Opacity(
                            opacity: _clamp01(labelOpacity),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(text,
                                    maxLines: 1,
                                    style: TextStyle(
                                        color: fg,
                                        decoration: TextDecoration.none,
                                        fontSize: h < 30 ? 12 : 14,
                                        fontWeight: FontWeight.w800)),
                              ),
                            ),
                          ),
                          Opacity(
                            opacity: _clamp01(plusOpacity),
                            child: Transform.scale(
                              scale: 0.6 + 0.4 * _clamp01(plusOpacity),
                              child: Icon(Icons.add_rounded,
                                  size: h * 0.6, color: fg),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        );
      });
}

// ------------------------- لافتة الإشعار -------------------------

/// أيقونة نوع الإشعار (تستعملها اللافتة وشاشة الإشعارات معاً).
IconData notificationTypeIcon(NotificationType t) => switch (t) {
      NotificationType.like => Icons.favorite_rounded,
      NotificationType.comment => Icons.chat_bubble_outline_rounded,
      NotificationType.reply => Icons.reply_rounded,
      NotificationType.follow => Icons.person_add_alt_1_rounded,
      NotificationType.mention => Icons.alternate_email_rounded,
      NotificationType.friendRequest => Icons.group_add_rounded,
      NotificationType.friendAccept => Icons.how_to_reg_rounded,
      NotificationType.storyReaction => Icons.auto_stories_rounded,
      NotificationType.bawhMatch => Icons.favorite_rounded,
    };

/// ألوان اللافتة حسب وضع الألوان المختار في الاستوديو.
({Color bg, Color fg, Color icon}) notificationColors(
    BuildContext context, AppCfg cfg) {
  final theme = Theme.of(context);
  final cs = theme.colorScheme;
  final b = theme.brightness;
  Color bg, fg;
  switch (cfg.str('nfColorMode')) {
    case 'surface':
      bg = Color.alphaBlend(cs.onSurface.withAlpha(14), cs.surface);
      fg = cs.onSurface;
    case 'custom':
      bg = cfg.modeColor('nfBg', b, cs.primary);
      fg = cfg.modeColor(
          'nfText',
          b,
          ThemeData.estimateBrightnessForColor(bg) == Brightness.dark
              ? Colors.white
              : const Color(0xFF111111));
    default:
      bg = cs.primary;
      fg = cs.onPrimary;
  }
  return (bg: bg, fg: fg, icon: cfg.modeColor('nfIconColor', b, fg));
}

/// شكل اللافتة نفسه (بلا موضع ولا حركة) ليُستعمل في الإشعار الحيّ وفي معاينة
/// الاستوديو بنفس الكود تماماً. [grow] من 0 (قطرة) إلى 1 (لافتة كاملة).
class NotificationBannerCard extends StatelessWidget {
  const NotificationBannerCard({
    super.key,
    required this.text,
    required this.cfg,
    this.type,
    this.grow = 1,
    this.width,
  });

  final String text;
  final AppCfg cfg;
  final NotificationType? type;
  final double grow;

  /// عرض اللافتة الكامل؛ null = يُحسب من الإعدادات وعرض الشاشة.
  final double? width;

  @override
  Widget build(BuildContext context) {
    final col = notificationColors(context, cfg);
    final full = width ??
        math.min(MediaQuery.sizeOf(context).width - 32, cfg.dbl('nfMaxWidth'));
    final minH = cfg.dbl('nfMinHeight');
    final radius = cfg.dbl('nfRadius');
    final iconSize = cfg.dbl('nfIconSize');
    final showIcon = cfg.flag('nfShowIcon');
    final icon = cfg.flag('nfIconByType') && type != null
        ? notificationTypeIcon(type!)
        : Icons.notifications_rounded;
    final base = Theme.of(context).textTheme.bodyMedium ?? const TextStyle();
    final style = AppFonts.style(
      cfg.str('nfFont'),
      base.copyWith(
        color: col.fg,
        decoration: TextDecoration.none,
        fontSize: cfg.dbl('nfTextSize'),
        fontWeight: cfg.flag('nfBold') ? FontWeight.w700 : FontWeight.w400,
      ),
    );
    final collapsed = math.max(minH, iconSize + 20);
    final w = collapsed + (full - collapsed) * grow;

    return Material(
      type: MaterialType.transparency,
      child: Container(
        width: w,
        constraints: BoxConstraints(minHeight: minH),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: col.bg,
          borderRadius: BorderRadius.circular(radius),
          border: cfg.flag('nfBorder')
              ? Border.all(color: col.fg.withAlpha(70), width: 1.2)
              : null,
          boxShadow: cfg.flag('nfShadow')
              ? [
                  BoxShadow(
                    color: Colors.black.withAlpha(60),
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (showIcon) Icon(icon, size: iconSize, color: col.icon),
            if (grow > 0.8 || !showIcon) ...[
              if (showIcon) const SizedBox(width: 10),
              Flexible(
                child: Text(
                  text,
                  maxLines: cfg.dbl('nfMaxLines').round().clamp(1, 4),
                  overflow: TextOverflow.ellipsis,
                  style: style,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// إشعار حيّ: قطرة (أو انزلاق / ظهور) من الموضع المختار ثم تتمدّد، وتعود كما جاءت.
class DropBanner extends StatefulWidget {
  const DropBanner(
      {super.key, required this.text, required this.onDone, this.type});

  final String text;
  final NotificationType? type;
  final VoidCallback onDone;

  @override
  State<DropBanner> createState() => _DropBannerState();
}

class _DropBannerState extends State<DropBanner>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 750));
  Timer? _hold;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _play();
  }

  Future<void> _play() async {
    try {
      await _c.forward().orCancel;
      final secs = AppStudio.config.value.dbl('nfDuration').clamp(1.5, 12.0);
      _hold = Timer(Duration(milliseconds: (secs * 1000).round()), _close);
    } on TickerCanceled {
      // أزيل الإشعار قبل انتهاء حركته.
    }
  }

  Future<void> _close() async {
    if (_closing || !mounted) return;
    _closing = true;
    _hold?.cancel();
    try {
      await _c.reverse().orCancel;
      widget.onDone();
    } on TickerCanceled {
      // أزيل الإشعار أثناء الإغلاق.
    }
  }

  @override
  void dispose() {
    _hold?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => StudioBuilder(builder: (context, cfg) {
        final pos = cfg.str('nfPosition');
        final anim = cfg.str('nfAnim');
        final offset = cfg.dbl('nfOffset');
        final mq = MediaQuery.of(context);
        final fromBottom = pos == 'bottom';
        final center = pos == 'center';

        return Positioned.fill(
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, __) {
              final fall = const Interval(0, 0.5, curve: Curves.easeOutBack)
                  .transform(_c.value);
              final grow =
                  const Interval(0.45, 1, curve: _spring).transform(_c.value);
              final ease = Curves.easeOutCubic.transform(_c.value);

              double dy = 0, opacity = 1, scale = 1, g = 1;
              switch (anim) {
                case 'slide':
                  dy = (1 - ease) * 160 * (fromBottom ? 1 : -1);
                  if (center) dy = 0;
                  opacity = _clamp01(_c.value * 2);
                case 'fade':
                  opacity = _clamp01(_c.value * 1.4);
                  scale = 0.92 + 0.08 * ease;
                default: // drop
                  dy = (1 - fall) * 150 * (fromBottom ? 1 : -1);
                  if (center) {
                    dy = 0;
                    scale = 0.5 + 0.5 * fall.clamp(0.0, 1.2);
                    opacity = _clamp01(_c.value * 3);
                  }
                  g = grow;
              }

              final card = GestureDetector(
                onTap: cfg.flag('nfTapDismiss') ? _close : null,
                child: Transform.translate(
                  offset: Offset(0, dy),
                  child: Transform.scale(
                    scale: scale,
                    child: Opacity(
                      opacity: _clamp01(opacity),
                      child: NotificationBannerCard(
                        text: widget.text,
                        cfg: cfg,
                        type: widget.type,
                        grow: g,
                      ),
                    ),
                  ),
                ),
              );

              return Align(
                alignment: center
                    ? Alignment.center
                    : fromBottom
                        ? Alignment.bottomCenter
                        : Alignment.topCenter,
                child: Padding(
                  padding: EdgeInsets.only(
                    top: center || fromBottom ? 0 : mq.padding.top + 8 + offset,
                    bottom: fromBottom ? mq.padding.bottom + 16 + offset : 0,
                  ),
                  child: card,
                ),
              );
            },
          ),
        );
      });
}

/// «يكتب الآن»: ثلاث قطرات تقترب وتبتعد، بلون الوضع (أو لون مخصّص من الاستوديو).
class TypingDrops extends StatefulWidget {
  const TypingDrops({super.key});

  @override
  State<TypingDrops> createState() => _TypingDropsState();
}

class _TypingDropsState extends State<TypingDrops>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1200))
    ..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => StudioBuilder(builder: (context, cfg) {
        final theme = Theme.of(context);
        final color = cfg.modeColor(
            'chTypingColor', theme.brightness, theme.colorScheme.primary);
        return SizedBox(
          width: 70,
          height: 26,
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, __) {
              final a = _c.value * 2 * math.pi;
              final gap = 15 + 5 * math.cos(a);
              return Stack(alignment: Alignment.center, children: [
                for (var i = 0; i < 3; i++)
                  Transform.translate(
                    offset: Offset((i - 1) * gap, 0),
                    child: Container(
                      width: 11 + 5 * math.max(0, math.sin(a - i * 1.6)),
                      height: 11 + 5 * math.max(0, math.sin(a - i * 1.6)),
                      decoration:
                          BoxDecoration(color: color, shape: BoxShape.circle),
                    ),
                  ),
              ]);
            },
          ),
        );
      });
}
