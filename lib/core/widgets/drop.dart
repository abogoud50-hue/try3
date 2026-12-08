import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

// هوية «القطرة»: شكل واحد بألوان التطبيق يتمدّد وينكمش ويلتحم.
const _spring = Cubic(0.5, 1.35, 0.4, 1);
const _dur = Duration(milliseconds: 560);

/// زر المتابعة: ينكمش إلى قطرة بعلامة صح وتلتحم به قطرة صغيرة.
class DropFollowButton extends StatelessWidget {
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
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: following ? 'إلغاء المتابعة' : 'متابعة',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: SizedBox(
            width: width,
            height: height,
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: following ? 1 : 0),
              duration: _dur,
              builder: (_, t, __) {
                final moving = t > 0 && t < 1;
                final size = height * 0.4;
                return Stack(
                  alignment: Alignment.center,
                  clipBehavior: Clip.none,
                  children: [
                    if (moving)
                      Transform.translate(
                        offset: Offset((1 - t) * width * 0.5, 0),
                        child: Container(
                          width: size,
                          height: size,
                          decoration: const BoxDecoration(
                              gradient: AppColors.brand,
                              shape: BoxShape.circle),
                        ),
                      ),
                    AnimatedContainer(
                      duration: _dur,
                      curve: _spring,
                      width: following ? height : width,
                      height: height,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        gradient: AppColors.brand,
                        borderRadius: BorderRadius.circular(height / 2),
                      ),
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        child: following
                            ? Icon(Icons.check_rounded,
                                key: const ValueKey(true),
                                size: height * 0.55,
                                color: Colors.white)
                            : FittedBox(
                                key: const ValueKey(false),
                                fit: BoxFit.scaleDown,
                                child: Text('متابعة',
                                    style: TextStyle(
                                        color: Colors.white,
                                        fontSize: height < 30 ? 12 : 14,
                                        fontWeight: FontWeight.w800)),
                              ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      );
}

/// إشعار: قطرة تنزل من الأعلى ثم تتمدّد، وتعود كما جاءت.
class DropBanner extends StatefulWidget {
  const DropBanner({super.key, required this.text, required this.onDone});

  final String text;
  final VoidCallback onDone;

  @override
  State<DropBanner> createState() => _DropBannerState();
}

class _DropBannerState extends State<DropBanner>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 750));

  @override
  void initState() {
    super.initState();
    _play();
  }

  Future<void> _play() async {
    try {
      await _c.forward().orCancel;
      await Future<void>.delayed(const Duration(seconds: 4));
      if (!mounted) return;
      await _c.reverse().orCancel;
      widget.onDone();
    } on TickerCanceled {
      // أزيل الإشعار قبل انتهاء حركته.
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final full = math.min(MediaQuery.sizeOf(context).width - 32, 420.0);
    final top = MediaQuery.paddingOf(context).top;
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) {
        final fall = const Interval(0, 0.5, curve: Curves.easeOutBack)
            .transform(_c.value);
        final grow =
            const Interval(0.45, 1, curve: _spring).transform(_c.value);
        return Positioned(
          top: -60 + (top + 68) * fall,
          left: 0,
          right: 0,
          child: Center(
            child: Container(
              width: 48 + (full - 48) * grow,
              constraints: const BoxConstraints(minHeight: 48),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                gradient: AppColors.brand,
                borderRadius: BorderRadius.circular(26),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.notifications_rounded,
                      size: 22, color: Colors.white),
                  if (_c.value > 0.8) ...[
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(widget.text,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context)
                              .textTheme
                              .bodyMedium
                              ?.copyWith(
                                  color: Colors.white,
                                  decoration: TextDecoration.none,
                                  fontWeight: FontWeight.w700)),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// «يكتب الآن»: ثلاث قطرات تقترب وتبتعد.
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
  Widget build(BuildContext context) => SizedBox(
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
                    decoration: const BoxDecoration(
                        gradient: AppColors.brand, shape: BoxShape.circle),
                  ),
                ),
            ]);
          },
        ),
      );
}
