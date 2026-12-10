import '../models/app_notification.dart';
import '../../core/utils/keywords.dart';
import '../models/app_user.dart';
import '../models/community.dart';
import '../models/community_group.dart';
import '../models/group_hit.dart';
import '../models/group_post.dart';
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
  Future<List<AppUser>> blockedUsers() async => const [];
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
  Future<List<AppUser>> connectionsOf(String userId, String kind) async {
    await _latency();
    return MockData.users.take(3).toList();
  }
  @override
  Future<void> removeFollower(String userId) async {}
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
  Future<List<Community>> allCommunities() async {
    await _latency(200);
    return _communities;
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
  Future<List<GroupHit>> groups(String query) async {
    await _latency(200);
    final q = query.trim();
    if (q.isEmpty) return const [];
    return [
      for (final list in MockCommunityRepository._groups.values)
        for (final g in list)
          if (_has(g.name, q) || _has(g.description, q))
            for (final c in _communities)
              if (c.id == g.communityId) GroupHit(group: g, community: c),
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

/// مجتمعات تجريبية في الذاكرة (تبقى طوال عمر التطبيق).
class MockCommunityRepository implements CommunityRepository {
  static final Set<String> _joined = {'c1'};
  static int _seq = 0;
  static final Map<String, List<CommunityGroup>> _groups = {
    'c1': const [
      CommunityGroup(
          id: 'g1',
          communityId: 'c1',
          name: 'القرّاء',
          description: 'نقاش الكتب التي نقرؤها هذا الشهر',
          members: 420,
          status: GroupStatus.member,
          isOwner: true),
      CommunityGroup(
          id: 'g2',
          communityId: 'c1',
          name: 'الكتّاب',
          description: 'مساحة لمشاركة النصوص وتبادل الملاحظات',
          privacy: GroupPrivacy.private,
          members: 96),
      CommunityGroup(
          id: 'g3',
          communityId: 'c1',
          name: 'مراجعات الروايات',
          members: 210),
    ],
    'c2': const [
      CommunityGroup(
          id: 'g4', communityId: 'c2', name: 'مطوّرو فلاتر', members: 300),
      CommunityGroup(
          id: 'g5',
          communityId: 'c2',
          name: 'الأجهزة والمراجعات',
          members: 150),
    ],
    'c3': const [
      CommunityGroup(
          id: 'g6', communityId: 'c3', name: 'رحلات السعودية', members: 120),
    ],
  };

  List<CommunityGroup> _of(String c) => _groups.putIfAbsent(c, () => []);

  void _replace(String id, CommunityGroup Function(CommunityGroup) f) {
    for (final list in _groups.values) {
      final i = list.indexWhere((g) => g.id == id);
      if (i >= 0) {
        list[i] = f(list[i]);
        return;
      }
    }
  }

  @override
  Future<bool> isMember(String communityId) async =>
      _joined.contains(communityId);

  @override
  Future<void> setMembership(String communityId, bool join) async {
    if (join) {
      _joined.add(communityId);
      return;
    }
    if (_of(communityId).any((g) => g.isOwner)) {
      throw StateError('owner_of_group');
    }
    _joined.remove(communityId);
    _groups[communityId] = [
      for (final g in _of(communityId))
        g.status == GroupStatus.none
            ? g
            : g.copyWith(
                status: GroupStatus.none,
                members: g.status == GroupStatus.member
                    ? g.members - 1
                    : g.members),
    ];
  }

  @override
  Future<List<CommunityGroup>> groups(String communityId) async {
    await _latency(150);
    return List.of(_of(communityId));
  }

  @override
  Future<void> createGroup(String communityId,
      {required String name,
      String description = '',
      GroupPrivacy privacy = GroupPrivacy.public}) async {
    _of(communityId).add(CommunityGroup(
      id: 'gn${_seq++}',
      communityId: communityId,
      name: name,
      description: description,
      privacy: privacy,
      members: 1,
      status: GroupStatus.member,
      isOwner: true,
    ));
  }

  @override
  Future<void> updateGroup(String id,
      {String? name, String? description, GroupPrivacy? privacy}) async {
    _replace(
        id,
        (g) => g.copyWith(
            name: name,
            description: description,
            privacy: privacy,
            // التحويل إلى «عامة» يقبل الطلبات المعلّقة
            pendingRequests: privacy == GroupPrivacy.public ? 0 : null));
  }

  @override
  Future<void> deleteGroup(String id) async {
    for (final list in _groups.values) {
      list.removeWhere((g) => g.id == id);
    }
  }

  @override
  Future<GroupStatus> joinGroup(String id) async {
    var result = GroupStatus.none;
    _replace(id, (g) {
      if (g.privacy == GroupPrivacy.public) {
        result = GroupStatus.member;
        return g.copyWith(status: result, members: g.members + 1);
      }
      result = GroupStatus.pending;
      return g.copyWith(status: result);
    });
    return result;
  }

  @override
  Future<void> leaveGroup(String id) async => _replace(
      id,
      (g) => g.copyWith(
          status: GroupStatus.none,
          members: g.status == GroupStatus.member ? g.members - 1 : g.members));

  @override
  Future<List<AppUser>> groupRequests(String id) async =>
      MockData.users.take(2).toList();

  @override
  Future<void> respondRequest(String groupId, String userId, bool accept) async {}

  static final Map<String, List<GroupPost>> _posts = {};
  static final Map<String, List<GroupReply>> _replies = {};

  @override
  Future<List<GroupPost>> groupPosts(String groupId) async =>
      List.of(_posts[groupId] ?? const []);

  @override
  Future<void> createGroupPost(String groupId,
      {required GroupPostKind kind,
      String title = '',
      String body = '',
      List<String> options = const []}) async {
    (_posts[groupId] ??= []).insert(
        0,
        GroupPost(
          id: 'gp${_seq++}',
          author: MockData.me,
          kind: kind,
          createdAt: DateTime.now(),
          title: title,
          body: body,
          options: options,
          votes: List.filled(options.length, 0),
        ));
  }

  @override
  Future<void> deleteGroupPost(String postId) async {
    for (final list in _posts.values) {
      list.removeWhere((p) => p.id == postId);
    }
  }

  void _update(String postId, GroupPost Function(GroupPost) f) {
    for (final list in _posts.values) {
      final i = list.indexWhere((p) => p.id == postId);
      if (i >= 0) list[i] = f(list[i]);
    }
  }

  GroupPost _copy(GroupPost p, {List<int>? votes, int? myVote, int? replies}) =>
      GroupPost(
        id: p.id,
        author: p.author,
        kind: p.kind,
        createdAt: p.createdAt,
        title: p.title,
        body: p.body,
        options: p.options,
        votes: votes ?? p.votes,
        myVote: myVote ?? p.myVote,
        replies: replies ?? p.replies,
      );

  @override
  Future<void> votePoll(String postId, int option) async =>
      _update(postId, (p) {
        final v = List.of(p.votes);
        final old = p.myVote;
        if (old != null) v[old]--;
        v[option]++;
        return _copy(p, votes: v, myVote: option);
      });

  @override
  Future<List<GroupReply>> groupReplies(String postId) async =>
      List.of(_replies[postId] ?? const []);

  @override
  Future<void> addGroupReply(String postId, String body) async {
    (_replies[postId] ??= [])
        .add(GroupReply(MockData.me, body, DateTime.now()));
    _update(postId, (p) => _copy(p, replies: p.replies + 1));
  }
}
