import 'app_user.dart';

class Post {
  const Post({
    required this.id,
    required this.author,
    required this.text,
    required this.createdAt,
    this.likes = 0,
    this.comments = 0,
    this.myReaction,
    this.myLevel = 1,
    this.reactions = const {},
    this.imageUrl,
    this.imageRatio = 'auto',
    this.visibility = 'public',
  });

  final String id;
  final AppUser author;
  final String text;
  final DateTime createdAt;

  /// مجموع التفاعلات.
  final int likes;
  final int comments;

  /// تفاعلي الحالي (heart | laugh | wow | sad | angry) أو null.
  final String? myReaction;

  /// شدة تفاعلي: ١ بالكاد، ٢ قليلًا، ٣ بشدة.
  final int myLevel;

  /// عدد كل تفاعل.
  final Map<String, int> reactions;
  final String? imageUrl;
  final String imageRatio; // auto | square | wide | tall
  final String visibility; // public | friends

  bool get isLiked => myReaction != null;

  Post copyWith({int? likes, int? comments, String? visibility}) => Post(
        id: id,
        author: author,
        text: text,
        createdAt: createdAt,
        likes: likes ?? this.likes,
        comments: comments ?? this.comments,
        myReaction: myReaction,
        myLevel: myLevel,
        reactions: reactions,
        imageUrl: imageUrl,
        imageRatio: imageRatio,
        visibility: visibility ?? this.visibility,
      );

  /// نسخة بعد أن أضع [r] (أو أزيل تفاعلي إن كان null).
  Post withReaction(String? r, [int level = 1]) {
    final lv = level.clamp(1, 3).toInt();
    if (r == myReaction) {
      if (r == null || lv == myLevel) return this;
      // نفس التفاعل بشدة مختلفة: تتغير الشدة فقط والأعداد كما هي.
      return Post(
        id: id,
        author: author,
        text: text,
        createdAt: createdAt,
        likes: likes,
        comments: comments,
        myReaction: r,
        myLevel: lv,
        reactions: reactions,
        imageUrl: imageUrl,
        imageRatio: imageRatio,
        visibility: visibility,
      );
    }
    final m = Map<String, int>.from(reactions);
    var total = likes;
    final old = myReaction;
    if (old != null) {
      final v = (m[old] ?? 0) - 1;
      if (v > 0) {
        m[old] = v;
      } else {
        m.remove(old);
      }
      total -= 1;
    }
    if (r != null) {
      m[r] = (m[r] ?? 0) + 1;
      total += 1;
    }
    return Post(
      id: id,
      author: author,
      text: text,
      createdAt: createdAt,
      likes: total < 0 ? 0 : total,
      comments: comments,
      myReaction: r,
      myLevel: r == null ? 1 : lv,
      reactions: m,
      imageUrl: imageUrl,
      imageRatio: imageRatio,
      visibility: visibility,
    );
  }

  /// كل أنواع التفاعل الموجودة في المنشور، من الأكثر استخداماً إلى الأقل.
  List<String> get rankedReactions {
    final keys = reactions.keys.where((k) => (reactions[k] ?? 0) > 0).toList()
      ..sort((a, b) => reactions[b]!.compareTo(reactions[a]!));
    if (keys.isEmpty && likes > 0) keys.add('heart');
    return keys;
  }

  /// أكثر التفاعلات استخداماً (٣ كحد أقصى)، ويدخل تفاعلي إن لم يكن بينها.
  List<String> get topReactions {
    final keys = reactions.keys.where((k) => (reactions[k] ?? 0) > 0).toList()
      ..sort((a, b) => reactions[b]!.compareTo(reactions[a]!));
    final top = keys.take(3).toList();
    final mine = myReaction;
    if (mine != null && !top.contains(mine)) {
      if (top.length >= 3) top.removeLast();
      top.add(mine);
    }
    if (top.isEmpty && likes > 0) top.add('heart');
    return top;
  }
}

/// شخص تفاعل مع منشور، مع نوع تفاعله.
class PostLiker {
  const PostLiker(this.user, this.reaction, {this.level = 1});
  final AppUser user;
  final String reaction;

  /// شدة التفاعل: ١ بالكاد، ٢ قليلًا، ٣ بشدة.
  final int level;
}
