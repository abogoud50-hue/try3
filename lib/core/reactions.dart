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
