import 'app_user.dart';

/// نوع المنشور داخل المجموعة.
enum GroupPostKind {
  post('منشور'),
  discussion('ساحة نقاش'),
  poll('استطلاع رأي');

  const GroupPostKind(this.label);
  final String label;
}

class GroupPost {
  const GroupPost({
    required this.id,
    required this.author,
    required this.kind,
    required this.createdAt,
    this.title = '',
    this.body = '',
    this.options = const [],
    this.votes = const [],
    this.myVote,
    this.replies = 0,
  });

  final String id;
  final AppUser author;
  final GroupPostKind kind;
  final DateTime createdAt;
  final String title;
  final String body;

  /// خيارات الاستطلاع وعدد أصوات كل خيار.
  final List<String> options;
  final List<int> votes;
  final int? myVote;
  final int replies;

  int get totalVotes => votes.fold(0, (a, b) => a + b);
}

class GroupReply {
  const GroupReply(this.author, this.body, this.createdAt);
  final AppUser author;
  final String body;
  final DateTime createdAt;
}
