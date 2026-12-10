class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.mine,
    required this.text,
    required this.createdAt,
    this.readAt,
    this.replyToId,
    this.editedAt,
  });

  final String id;
  final bool mine;
  final String text;
  final DateTime createdAt;

  /// وقت قراءة الطرف الآخر للرسالة (للرسائل المرسلة منّي)، أو null.
  final DateTime? readAt;

  /// معرّف الرسالة التي يردّ عليها هذا الرسالة، أو null.
  final String? replyToId;

  /// وقت آخر تعديل للرسالة، أو null إن لم تُعدَّل.
  final DateTime? editedAt;

  bool get isRead => readAt != null;
}
