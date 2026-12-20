import 'app_user.dart';

enum NotificationType {
  like,
  comment,
  reply,
  follow,
  mention,
  friendRequest,
  friendAccept,
  storyReaction,
  bawhMatch,
}

NotificationType notificationTypeFrom(Object? v) => switch (v) {
      'friend_request' => NotificationType.friendRequest,
      'friend_accept' => NotificationType.friendAccept,
      'story_reaction' => NotificationType.storyReaction,
      'bawh_match' => NotificationType.bawhMatch,
      _ => NotificationType.values.firstWhere((t) => t.name == v,
          orElse: () => NotificationType.like),
    };

/// الجملة تبدأ بالفعل ثم الاسم: «علّق أحمد على منشورك» / «علّقت سارة ...».
/// [female] تكون true فقط إن كان الجنس أنثى وغير مخفي.
String notificationSentence(NotificationType t, String name,
    {bool female = false}) {
  final ta = female ? 'ت' : '';
  return switch (t) {
    NotificationType.like => 'أعجب$ta $name بمنشورك',
    NotificationType.comment => 'علّق$ta $name على منشورك',
    NotificationType.reply => 'قام$ta $name بالرد على تعليقك',
    NotificationType.follow => 'بدأ$ta $name بمتابعتك',
    NotificationType.mention =>
      '${female ? 'ذكرتك' : 'ذكرك'} $name في منشور',
    NotificationType.friendRequest => 'أرسل$ta $name لك طلب صداقة',
    NotificationType.friendAccept => 'قبل$ta $name طلب صداقتك',
    NotificationType.storyReaction => 'تفاعل$ta $name مع قصتك',
    NotificationType.bawhMatch => 'تطابقت رغبتك في بوح مع $name، الدردشة مفتوحة الآن 💌',
  };
}

class AppNotification {
  const AppNotification({
    required this.id,
    required this.user,
    required this.type,
    required this.text,
    required this.createdAt,
    this.isRead = false,
    this.postId,
    this.commentId,
    this.preview,
  });

  final String id;
  final AppUser user;
  final NotificationType type;
  final String text;
  final DateTime createdAt;
  final bool isRead;
  final String? postId;
  final String? commentId;
  final String? preview;
}
