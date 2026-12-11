import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/config/supabase_config.dart';
import 'mock/mock_repositories.dart';
import 'models/app_notification.dart';
import 'models/app_user.dart';
import 'models/community.dart';
import 'models/community_group.dart';
import 'models/group_post.dart';
import 'models/conversation.dart';
import 'models/profile_data.dart';
import 'models/story.dart';
import 'models/trending_topic.dart';
import 'repositories/repositories.dart';
import 'supabase/supabase_repositories.dart';

// عند ضبط Supabase تُستخدم البيانات الحقيقية، وإلا البيانات التجريبية.
bool get _live => SupabaseConfig.isConfigured;

final userRepositoryProvider = Provider<UserRepository>(
  (ref) => _live ? SupabaseUserRepository() : MockUserRepository(),
);

final currentUserProvider = Provider<AppUser>(
  (ref) => ref.watch(userRepositoryProvider).currentUser,
);

final postRepositoryProvider = Provider<PostRepository>((ref) {
  final me = ref.watch(currentUserProvider);
  return _live ? SupabasePostRepository(me: me) : MockPostRepository(author: me);
});

final profileRepositoryProvider = Provider<ProfileRepository>((ref) {
  ref.watch(currentUserProvider);
  return _live ? SupabaseProfileRepository() : MockProfileRepository();
});

final myProfileProvider = FutureProvider<ProfileData>(
  (ref) => ref.watch(profileRepositoryProvider).myProfile(),
);

final searchRepositoryProvider = Provider<SearchRepository>((ref) {
  ref.watch(currentUserProvider);
  return _live ? SupabaseSearchRepository() : MockSearchRepository();
});

/// من يتابعني (لقسم «المتابعات» في أيقونة الطلبات).
final followersProvider = FutureProvider.autoDispose<List<AppUser>>(
  (ref) => ref.watch(profileRepositoryProvider).followers(),
);

final communityRepositoryProvider = Provider<CommunityRepository>((ref) {
  ref.watch(currentUserProvider);
  return _live ? SupabaseCommunityRepository() : MockCommunityRepository();
});

/// مجموعات مجتمع معيّن.
final communityGroupsProvider = FutureProvider
    .family<List<CommunityGroup>, String>(
  (ref, communityId) =>
      ref.watch(communityRepositoryProvider).groups(communityId),
);

/// منشورات مجموعة معيّنة.
final groupPostsProvider =
    FutureProvider.autoDispose.family<List<GroupPost>, String>(
  (ref, groupId) =>
      ref.watch(communityRepositoryProvider).groupPosts(groupId),
);

/// ردود منشور داخل مجموعة.
final groupRepliesProvider =
    FutureProvider.autoDispose.family<List<GroupReply>, String>(
  (ref, postId) =>
      ref.watch(communityRepositoryProvider).groupReplies(postId),
);

/// هل أنا عضو في هذا المجتمع؟
final communityMemberProvider =
    FutureProvider.autoDispose.family<bool, String>(
  (ref, communityId) =>
      ref.watch(communityRepositoryProvider).isMember(communityId),
);

final chatRepositoryProvider = Provider<ChatRepository>((ref) {
  ref.watch(currentUserProvider);
  return _live ? SupabaseChatRepository() : MockChatRepository();
});

final notificationRepositoryProvider = Provider<NotificationRepository>((ref) {
  ref.watch(currentUserProvider);
  return _live ? SupabaseNotificationRepository() : MockNotificationRepository();
});

final socialRepositoryProvider = Provider<SocialRepository>((ref) {
  ref.watch(currentUserProvider);
  return _live ? SupabaseSocialRepository() : NoopSocialRepository();
});

// ─────────────────────────────────────────────────────────────
// بيانات للقراءة فقط تستهلكها الشاشات
// ─────────────────────────────────────────────────────────────
final suggestedUsersProvider = FutureProvider<List<AppUser>>((ref) {
  ref.watch(currentUserProvider);
  return ref.watch(userRepositoryProvider).suggestedUsers();
});

/// الاستكشاف: مستخدمو التطبيق بترتيب عشوائي في كل تحميل.
final explorePeopleProvider = FutureProvider<List<AppUser>>((ref) async {
  ref.watch(currentUserProvider);
  final list = [...await ref.watch(userRepositoryProvider).suggestedUsers()];
  list.shuffle();
  return list;
});

/// الاستكشاف: المجتمعات المتاحة.
final exploreCommunitiesProvider =
    FutureProvider<List<Community>>((ref) {
  ref.watch(currentUserProvider);
  return ref.watch(searchRepositoryProvider).allCommunities();
});

final trendingProvider = FutureProvider<List<TrendingTopic>>(
  (ref) => ref.watch(postRepositoryProvider).trendingTopics(),
);

final conversationsProvider = FutureProvider<List<Conversation>>(
  (ref) => ref.watch(chatRepositoryProvider).fetchConversations(),
);

final notificationsProvider = FutureProvider<List<AppNotification>>(
  (ref) => ref.watch(notificationRepositoryProvider).fetchNotifications(),
);

final followingIdsProvider = FutureProvider<Set<String>>(
  (ref) => ref.watch(socialRepositoryProvider).followingIds(),
);

/// قصة قيد الرفع: تظهر فوراً في دائرة «قصتك» مع مؤشر تحميل.
class PendingStory {
  const PendingStory({this.image, this.text = ''});

  final Uint8List? image;
  final String text;
}

final pendingStoryProvider = StateProvider<PendingStory?>((ref) => null);

final storiesProvider = FutureProvider<List<StoryGroup>>(
  (ref) => ref.watch(socialRepositoryProvider).stories(),
);

/// مجموع الرسائل غير المقروءة (يظهر على أيقونة الرسائل).
final unreadMessagesProvider = Provider<int>(
  (ref) =>
      ref
          .watch(conversationsProvider)
          .valueOrNull
          ?.fold<int>(0, (a, c) => a + c.unread) ??
      0,
);
