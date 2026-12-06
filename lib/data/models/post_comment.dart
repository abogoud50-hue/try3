import 'app_user.dart';

class PostComment {
  const PostComment({
    required this.id,
    required this.author,
    required this.text,
    required this.createdAt,
    this.parentId,
    this.likes = 0,
    this.dislikes = 0,
    this.myReaction = 0,
  });

  final String id;
  final AppUser author;
  final String text;
  final DateTime createdAt;

  /// معرّف التعليق الأصلي إن كان هذا رداً.
  final String? parentId;
  final int likes;
  final int dislikes;

  /// 1 إعجاب، -1 عدم إعجاب، 0 لا شيء.
  final int myReaction;

  PostComment withReaction(int value) {
    var l = likes, d = dislikes;
    if (myReaction == 1) l--;
    if (myReaction == -1) d--;
    if (value == 1) l++;
    if (value == -1) d++;
    return PostComment(
      id: id,
      author: author,
      text: text,
      createdAt: createdAt,
      parentId: parentId,
      likes: l,
      dislikes: d,
      myReaction: value,
    );
  }
}
