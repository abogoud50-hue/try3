import 'app_user.dart';

class Conversation {
  const Conversation({
    required this.id,
    required this.user,
    required this.lastMessage,
    required this.time,
    this.unread = 0,
  });

  final String id;
  final AppUser user;
  final String lastMessage;
  final String time;
  final int unread;
}
