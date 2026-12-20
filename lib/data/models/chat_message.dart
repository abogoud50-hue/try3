class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.mine,
    required this.text,
    required this.createdAt,
    this.readAt,
    this.replyToId,
    this.editedAt,
    this.mediaUrl,
    this.mediaType,
    this.mediaSecs,
    this.whisper = false,
    this.whisperSeenAt,
    this.expiresAt,
    this.pinnedAt,
    this.bawh = false,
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

  /// مرفق الرسالة: رابط + نوعه ('image' أو 'audio') + مدة الصوت بالثواني.
  final String? mediaUrl;
  final String? mediaType;
  final int? mediaSecs;

  /// رسالة همس: مموّهة عند المستلم حتى يضغط مطوّلاً، ثم تختفي.
  final bool whisper;
  final DateTime? whisperSeenAt;

  /// رسالة مؤقتة: تختفي بعد هذا الوقت.
  final DateTime? expiresAt;

  /// وقت التثبيت (null = غير مثبّتة).
  final DateTime? pinnedAt;

  /// رسالة افتتاح من منصة «بوح» (ليست من أي مستخدم).
  final bool bawh;

  bool get isExpired =>
      expiresAt != null && !expiresAt!.isAfter(DateTime.now());
  bool get pinned => pinnedAt != null;

  bool get whisperGone => whisper && whisperSeenAt != null;

  /// نسخة بعد قراءة الهمس (تُمسح الكتابة محلياً مثل الخادم).
  ChatMessage seen() => ChatMessage(
        id: id,
        mine: mine,
        text: '*',
        createdAt: createdAt,
        readAt: readAt ?? DateTime.now(),
        replyToId: replyToId,
        editedAt: editedAt,
        whisper: true,
        whisperSeenAt: DateTime.now(),
        expiresAt: expiresAt,
        pinnedAt: pinnedAt,
      );

  bool get hasMedia => mediaUrl != null && mediaUrl!.isNotEmpty;
  bool get isImage => hasMedia && mediaType == 'image';
  bool get isAudio => hasMedia && mediaType == 'audio';

  bool get isRead => readAt != null;
}

/// تفاعل شخص على رسالة (heart / laugh / wow / sad / angry).
class MessageReaction {
  const MessageReaction(this.userId, this.reaction);

  final String userId;
  final String reaction;
}


/// رسالة افتتاح محادثة «بوح» تُخزَّن كرمز (bawh:talk ...) ونعرضها بنص عربي.
String bawhLabel(String text) {
  if (!text.startsWith('bawh:')) return text;
  return switch (text.substring(5)) {
    'miss' => '💌 بوح: تطابق «اشتقت لك» متبادل بينكما، الدردشة مفتوحة الآن',
    'confess' => '💌 بوح: تطابق اعتراف متبادل بينكما، الدردشة مفتوحة الآن',
    'friend' => '💌 بوح: تطابق رغبة صداقة متبادلة، الدردشة مفتوحة الآن',
    'apology' => '💌 بوح: تطابق رغبة صلح متبادلة، الدردشة مفتوحة الآن',
    _ => '💌 بوح: تطابق رغبة تواصل متبادلة، الدردشة مفتوحة الآن',
  };
}
