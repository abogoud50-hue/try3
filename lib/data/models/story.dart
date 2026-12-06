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
    this.audioPath,
    this.audioSeconds,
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

  /// قصة صوتية (حتى 30 ثانية): مسار الملف ومدته بالثواني.
  final String? audioPath;
  final int? audioSeconds;

  bool get hasAudio => audioPath != null && audioPath!.isNotEmpty;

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
        audioPath: audioPath,
        audioSeconds: audioSeconds,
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
