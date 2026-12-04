class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.mine,
    required this.text,
    required this.createdAt,
  });

  final String id;
  final bool mine;
  final String text;
  final DateTime createdAt;
}
