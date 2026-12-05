import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/config/supabase_config.dart';
import 'mock/mock_repositories.dart';
import 'models/app_notification.dart';
import 'models/app_user.dart';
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

/// من يتابعني (لقسم «المتابعون» في أيقونة الطلبات).
final followersProvider = FutureProvider.autoDispose<List<AppUser>>(
  (ref) => ref.watch(profileRepositoryProvider).followers(),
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
