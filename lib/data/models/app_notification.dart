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
}

NotificationType notificationTypeFrom(Object? v) => switch (v) {
      'friend_request' => NotificationType.friendRequest,
      'friend_accept' => NotificationType.friendAccept,
      'story_reaction' => NotificationType.storyReaction,
      _ => NotificationType.values.firstWhere((t) => t.name == v,
          orElse: () => NotificationType.like),
    };

/// الجملة تبدأ بالفعل ثم الاسم: «علّق أحمد على منشورك».
String notificationSentence(NotificationType t, String name) => switch (t) {
      NotificationType.like => 'أعجب $name بمنشورك',
      NotificationType.comment => 'علّق $name على منشورك',
      NotificationType.reply => 'قام $name بالرد على تعليقك',
      NotificationType.follow => 'بدأ $name بمتابعتك',
      NotificationType.mention => 'ذكرك $name في منشور',
      NotificationType.friendRequest => 'أرسل $name لك طلب صداقة',
      NotificationType.friendAccept => 'قبل $name طلب صداقتك',
      NotificationType.storyReaction => 'تفاعل $name مع قصتك',
    };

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
