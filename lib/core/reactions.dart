import 'package:flutter/material.dart';

/// تفاعل واحد. الترتيب في القائمة من اليسار إلى اليمين: القلب أولاً.
class Reaction {
  const Reaction(this.key, this.emoji, this.color);
  final String key;
  final String emoji;
  final Color color;
}

const List<Reaction> kReactions = [
  Reaction('heart', '❤️', Color(0xFFFF4F8B)),
  Reaction('laugh', '😂', Color(0xFFE8A317)),
  Reaction('wow', '😮', Color(0xFF0FA3A3)),
  Reaction('sad', '😢', Color(0xFF4C7DE0)),
  Reaction('angry', '😡', Color(0xFFE5392B)),
];

/// التفاعل الذي يضعه الضغط المزدوج.
const String kQuickReaction = 'heart';

/// مستويات شدة التفاعل: ١ بالكاد، ٢ قليلًا، ٣ بشدة.
const List<String> kLevelNames = ['بالكاد', 'قليلًا', 'بشدة'];

/// مستوى الضغطة السريعة والضغط المزدوج (أقصر مدة = أول مستوى).
const int kDefaultLevel = 1;

/// المدة (بالمللي ثانية) التي يكتمل عندها الشريط كله (المستويات الثلاثة).
const int kLevelFullMs = 1800;

Reaction? reactionOf(String? key) {
  for (final r in kReactions) {
    if (r.key == key) return r;
  }
  return null;
}

/// شكل التفاعل. مكان واحد لتبديله لاحقاً بأشكال مخصصة.
class ReactionIcon extends StatelessWidget {
  const ReactionIcon(this.reaction, {super.key, this.size = 16});
  final Reaction reaction;
  final double size;

  @override
  Widget build(BuildContext context) {
    final fallback = Text(
      reaction.emoji,
      style: TextStyle(fontSize: size * 0.9, height: 1.1),
    );
    Widget img(String ext, Widget Function() next) => Image.asset(
          'assets/reactions/${reaction.key}.$ext',
          width: size,
          height: size,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.medium,
          errorBuilder: (_, __, ___) => next(),
        );
    return SizedBox(
      width: size,
      height: size,
      child: img('png', () => img('webp', () => Center(child: fallback))),
    );
  }
}

/// خط من ٣ أجزاء يمتلئ حسب المستوى. [fill] من ٠ إلى ٣ (يقبل الكسور أثناء
/// الضغط المطوّل؛ ويكون ١/٢/٣ في عرض المتفاعلين).
class LevelBar extends StatelessWidget {
  const LevelBar({
    super.key,
    required this.fill,
    required this.color,
    this.segWidth = 18,
    this.height = 4,
  });

  final double fill;
  final Color color;
  final double segWidth;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var k = 0; k < 3; k++) ...[
          if (k > 0) const SizedBox(width: 3),
          ClipRRect(
            borderRadius: BorderRadius.circular(height),
            child: SizedBox(
              width: segWidth,
              height: height,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: ColoredBox(color: color.withAlpha(50)),
                  ),
                  Positioned.fill(
                    child: FractionallySizedBox(
                      alignment: AlignmentDirectional.centerStart,
                      widthFactor: (fill - k).clamp(0.0, 1.0).toDouble(),
                      child: ColoredBox(color: color),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}
