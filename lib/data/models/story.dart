import 'app_user.dart';

const storyLifetime = Duration(hours: 24);

class Story {
  const Story({
    required this.id,
    required this.text,
    required this.createdAt,
    this.viewCount = 0,
    this.viewed = false,
    this.myReaction,
    this.imageUrl,
    this.textDx,
    this.textDy,
    this.textScale = 1.0,
    this.bgColor,
    this.textFont,
    this.textColor,
    this.imgDx = 0,
    this.imgDy = 0,
    this.imgScale = 1.0,
  });

  final String id;
  final String text;
  final DateTime createdAt;

  /// عدد المشاهدات (يظهر لصاحب القصة فقط).
  final int viewCount;

  /// هل شاهدتها أنا.
  final bool viewed;

  /// تفاعلي الحالي (إيموجي) أو null.
  final String? myReaction;

  /// صورة القصة (اختيارية).
  final String? imageUrl;

  /// موضع مركز النص اليدوي (-1..1 من الشاشة) — null = التخطيط الافتراضي القديم.
  final double? textDx;
  final double? textDy;

  /// معامل حجم النص (1.0 = الحجم الافتراضي).
  final double textScale;

  /// لون خلفية القصة (ARGB) — null = التدرّج القديم بلون المستخدم.
  final int? bgColor;

  /// مفتاح خط النص (AppFonts) — null = خط التطبيق.
  final String? textFont;

  /// لون النص (ARGB) — null = تلقائي حسب الخلفية.
  final int? textColor;

  /// موضع الصورة (إزاحة عن المركز -1..1) وحجمها (معامل).
  final double imgDx;
  final double imgDy;
  final double imgScale;

  bool get hasCustomText => textDx != null && textDy != null;

  bool get hasImage => imageUrl != null && imageUrl!.isNotEmpty;

  DateTime get expiresAt => createdAt.add(storyLifetime);
  bool get expired => DateTime.now().isAfter(expiresAt);

  Story copyWith({bool? viewed, String? myReaction, bool clearReaction = false}) =>
      Story(
        id: id,
        text: text,
        createdAt: createdAt,
        viewCount: viewCount,
        viewed: viewed ?? this.viewed,
        myReaction: clearReaction ? null : (myReaction ?? this.myReaction),
        imageUrl: imageUrl,
        textDx: textDx,
        textDy: textDy,
        textScale: textScale,
        bgColor: bgColor,
        textFont: textFont,
        textColor: textColor,
        imgDx: imgDx,
        imgDy: imgDy,
        imgScale: imgScale,
      );
}

class StoryGroup {
  const StoryGroup({required this.user, required this.items});

  final AppUser user;
  final List<Story> items;

  bool get allViewed => items.every((s) => s.viewed);
}

/// مشاهِد قصة (لقائمة المشاهدين عند صاحب القصة).
class StoryViewerInfo {
  const StoryViewerInfo({required this.user, required this.viewedAt, this.reaction});

  final AppUser user;
  final DateTime viewedAt;
  final String? reaction;
}

/// إعدادات خصوصية القصص.
/// mode: followers = متابعوني، friends = الأصدقاء، custom = أشخاص محددون.
class StoryPrivacy {
  const StoryPrivacy({
    this.mode = 'followers',
    this.allowed = const [],
    this.excluded = const [],
  });

  final String mode;
  final List<AppUser> allowed;
  final List<AppUser> excluded;
}
