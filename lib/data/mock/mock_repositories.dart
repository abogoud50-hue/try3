import '../models/app_notification.dart';
import '../../core/utils/keywords.dart';
import '../models/app_user.dart';
import '../models/community.dart';
import '../models/keyword_hit.dart';
import '../models/conversation.dart';
import '../models/post.dart';
import '../models/profile_data.dart';
import '../models/trending_topic.dart';
import '../repositories/repositories.dart';
import 'mock_data.dart';

Future<void> _latency([int ms = 350]) =>
    Future<void>.delayed(Duration(milliseconds: ms));

class MockUserRepository implements UserRepository {
  @override
  AppUser get currentUser => MockData.me;

  @override
  Future<List<AppUser>> suggestedUsers() async {
    await _latency();
    return MockData.users;
  }
}

class MockPostRepository implements PostRepository {
  MockPostRepository({required this.author});

  final AppUser author;

  @override
  Future<void> deletePost(String id) async {}

  @override
  Future<void> setVisibility(String id, String visibility) async {}

  @override
  Future<void> reportPost(String id, String reason) async {}

  @override
  Future<List<Post>> fetchFeed() async {
    await _latency(500);
    return MockData.feed();
  }

  @override
  Future<Post> create(String text,
      {String visibility = 'public',
      String? imageUrl,
      String imageRatio = 'auto'}) async {
    await _latency(200);
    return Post(
      id: 'local_${DateTime.now().microsecondsSinceEpoch}',
      author: author,
      text: text,
      createdAt: DateTime.now(),
    );
  }

  @override
  Future<List<TrendingTopic>> trendingTopics() async {
    await _latency();
    return MockData.trending;
  }
}

class MockChatRepository implements ChatRepository {
  @override
  Future<List<Conversation>> fetchConversations() async {
    await _latency();
    return MockData.conversations;
  }
}

class MockNotificationRepository implements NotificationRepository {
  @override
  Future<List<AppNotification>> fetchNotifications() async {
    await _latency();
    return MockData.notifications();
  }

  @override
  Future<void> deleteNotification(String id) async {}

  @override
  Future<void> clearNotifications() async {}
}

class MockProfileRepository implements ProfileRepository {
  @override
  Future<ProfileData> myProfile() async {
    await _latency();
    return ProfileData(
      user: MockData.me,
      location: 'الرياض',
      joinedAt: DateTime(2024, 5, 1),
      followers: 6,
      following: 64,
    );
  }

  @override
  Future<List<Post>> myPosts() async => const [];

  @override
  Future<void> update(ProfileEdit edit) async =>
      throw UnsupportedError('تعديل الملف يحتاج ربط Supabase');

  @override
  Future<ProfileData?> profileOf(String userId) async => null;
  @override
  Future<String?> userIdByHandle(String handle) async => null;
  @override
  Future<List<Post>> postsOf(String userId) async => const [];
  @override
  Future<List<Community>> communitiesOf(String userId) async => const [];
  @override
  Future<String> friendRequest(String userId) async => 'pending_out';
  @override
  Future<bool> followsMe(String userId) async => true;
  @override
  Future<void> reportUser(String userId, String reason) async {}
  @override
  Future<void> blockUser(String userId) async {}
  @override
  Future<void> unblockUser(String userId) async {}
  @override
  Future<bool> isBlocked(String userId) async => false;
  @override
  Future<Map<String, int>> sharedActivity(String userId) async => const {
        'mutual_friends': 3,
        'my_likes': 5,
        'their_likes': 2,
        'my_comments': 1,
        'their_comments': 4,
      };
  @override
  Future<String> friendRespond(String userId, bool accept) async =>
      accept ? 'friends' : 'none';
  @override
  Future<String> friendRemove(String userId) async => 'none';
  @override
  Future<List<AppUser>> incomingRequests() async => const [];
  @override
  Future<List<AppUser>> followers() async {
    await _latency();
    return MockData.users.take(3).toList();
  }
  @override
  Future<void> updatePrivacy({
    bool? isPrivate,
    String? avatarVisibility,
    String? coverVisibility,
  }) async {}
  @override
  Future<List<PostLiker>> likers(String postId) async => const [];
}

class MockSearchRepository implements SearchRepository {
  static const _communities = [
    Community(
        id: 'c1',
        name: 'نادي القراءة',
        description: 'نقاشات أسبوعية حول الكتب والروايات',
        members: 1240),
    Community(
        id: 'c2',
        name: 'عشاق التقنية',
        description: 'أخبار وتجارب في البرمجة والأجهزة',
        members: 860),
    Community(
        id: 'c3',
        name: 'رحّالة',
        description: 'وجهات وتجارب سفر ونصائح',
        members: 530),
  ];

  bool _has(String text, String q) => text.toLowerCase().contains(q.toLowerCase());

  @override
  Future<List<AppUser>> people(String query) async {
    await _latency(200);
    final q = query.replaceAll('@', '').trim();
    if (q.isEmpty) return const [];
    return [
      for (final u in MockData.users)
        if (_has(u.name, q) || _has(u.handle, q)) u,
    ];
  }

  @override
  Future<List<Community>> communities(String query) async {
    await _latency(200);
    final q = query.trim();
    if (q.isEmpty) return const [];
    return [
      for (final c in _communities)
        if (_has(c.name, q) || _has(c.description, q)) c,
    ];
  }

  @override
  Future<List<Post>> posts(String query) async {
    await _latency(200);
    final q = query.trim();
    if (q.isEmpty) return const [];
    return [
      for (final p in MockData.feed())
        if (_has(p.text, q)) p,
    ];
  }

  @override
  Future<List<KeywordHit>> keywords(String query) async {
    await _latency(200);
    return extractKeywords([
      for (final p in MockData.feed()) p.text,
      for (final t in MockData.trending) t.tag,
    ], query);
  }
}
