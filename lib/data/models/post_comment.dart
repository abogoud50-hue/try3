import 'app_user.dart';

class PostComment {
  const PostComment({
    required this.id,
    required this.author,
    required this.text,
    required this.createdAt,
  });

  final String id;
  final AppUser author;
  final String text;
  final DateTime createdAt;
}
