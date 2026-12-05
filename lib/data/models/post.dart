import 'app_user.dart';

class Post {
  const Post({
    required this.id,
    required this.author,
    required this.text,
    required this.createdAt,
    this.likes = 0,
    this.comments = 0,
    this.isLiked = false,
    this.imageUrl,
    this.imageRatio = 'auto',
  });

  final String id;
  final AppUser author;
  final String text;
  final DateTime createdAt;
  final int likes;
  final int comments;
  final bool isLiked;
  final String? imageUrl;
  final String imageRatio; // auto | square | wide | tall

  Post copyWith({int? likes, int? comments, bool? isLiked}) => Post(
        id: id,
        author: author,
        text: text,
        createdAt: createdAt,
        likes: likes ?? this.likes,
        comments: comments ?? this.comments,
        isLiked: isLiked ?? this.isLiked,
        imageUrl: imageUrl,
        imageRatio: imageRatio,
      );
}
