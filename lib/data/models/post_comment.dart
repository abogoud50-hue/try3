import 'app_user.dart';

class PostComment {
  const PostComment({
    required this.id,
    required this.author,
    required this.text,
    required this.createdAt,
    this.parentId,
    this.editedAt,
    this.likes = 0,
    this.dislikes = 0,
    this.myReaction = 0,
    this.myKind,
  });

  final String id;
  final AppUser author;
  final String text;
  final DateTime createdAt;

  /// معرّف التعليق الأصلي إن كان هذا رداً.
  final String? parentId;

  /// وقت آخر تعديل (null = لم يُعدَّل).
  final DateTime? editedAt;
  final int likes;
  final int dislikes;

  /// 1 إعجاب، -1 عدم إعجاب، 0 لا شيء.
  final int myReaction;

  /// نوع تفاعلي (heart | laugh | wow | sad | angry) عندما يكون myReaction = 1.
  final String? myKind;

  PostComment withText(String newText) => PostComment(
        id: id,
        author: author,
        text: newText,
        createdAt: createdAt,
        parentId: parentId,
        editedAt: DateTime.now(),
        likes: likes,
        dislikes: dislikes,
        myReaction: myReaction,
        myKind: myKind,
      );

  PostComment withReaction(int value, [String? kind]) {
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
      editedAt: editedAt,
      likes: l,
      dislikes: d,
      myReaction: value,
      myKind: value == 1 ? (kind ?? 'heart') : null,
    );
  }
}
