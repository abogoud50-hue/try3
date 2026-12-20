import 'dart:typed_data';

import '../models/chat_message.dart';
import '../models/post_comment.dart';
import '../models/story.dart';
import '../models/app_notification.dart';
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

/// عقود الوصول للبيانات. الواجهات تتعامل معها فقط؛
/// وفي المرحلة القادمة نضيف تنفيذ Firebase ونبدّله في providers.dart.
abstract class UserRepository {
  AppUser get currentUser;
  Future<List<AppUser>> suggestedUsers();
}

abstract class PostRepository {
  Future<List<Post>> fetchFeed();
  Future<Post> create(String text,
      {String visibility = 'public',
      String? imageUrl,
      String imageRatio = 'auto'});
  Future<List<TrendingTopic>> trendingTopics();
  Future<void> deletePost(String id);
  Future<void> setVisibility(String id, String visibility);
  Future<void> reportPost(String id, String reason);
}

abstract class ProfileRepository {
  Future<ProfileData> myProfile();
  Future<List<Post>> myPosts();
  Future<void> update(ProfileEdit edit);
  Future<ProfileData?> profileOf(String userId);
  Future<String?> userIdByHandle(String handle);
  Future<List<Post>> postsOf(String userId);
  Future<List<Community>> communitiesOf(String userId);
  Future<String> friendRequest(String userId);

  /// هل يتابعني هذا المستخدم؟ (الصداقة تشترط متابعة متبادلة).
  Future<bool> followsMe(String userId);
  Future<void> reportUser(String userId, String reason);
  Future<void> blockUser(String userId);
  Future<void> unblockUser(String userId);
  Future<bool> isBlocked(String userId);
  Future<List<AppUser>> blockedUsers();

  /// نشاطي المشترك مع المستخدم: mutual_friends, my_likes, their_likes,
  /// my_comments, their_comments.
  Future<Map<String, int>> sharedActivity(String userId);
  Future<String> friendRespond(String userId, bool accept);
  Future<String> friendRemove(String userId);
  Future<List<AppUser>> incomingRequests();
  Future<List<AppUser>> followers();

  /// قائمة اتصالات مستخدم: kind = followers | following | friends.
  Future<List<AppUser>> connectionsOf(String userId, String kind);

  /// يجعل المتابِع يتوقف عن متابعتي (ويُنهي الصداقة إن وُجدت).
  Future<void> removeFollower(String userId);
  Future<void> updatePrivacy({
    bool? isPrivate,
    String? avatarVisibility,
    String? coverVisibility,
  });
  Future<List<PostLiker>> likers(String postId);
}

abstract class ChatRepository {
  Future<List<Conversation>> fetchConversations();
}

abstract class NotificationRepository {
  Future<List<AppNotification>> fetchNotifications();

  /// حذف إشعار واحد من قائمتي.
  Future<void> deleteNotification(String id);

  /// حذف كل إشعاراتي.
  Future<void> clearNotifications();
}

/// إعجاب / تعليق / رسائل / قراءة الإشعارات.
abstract class SocialRepository {
  /// وضع تفاعلي على المنشور (heart | laugh | wow | sad | angry)، أو إزالته بـ null.
  /// [level]: شدة التفاعل ١ (بالكاد) ٢ (قليلًا) ٣ (بشدة).
  Future<void> setReaction(String postId, String? reaction, {int level = 1});
  Future<List<PostComment>> comments(String postId);
  Future<void> addComment(String postId, String text, {String? parentId});
  Future<void> reportComment(String commentId, String reason);
  Future<void> editComment(String commentId, String text);
  Future<void> deleteComment(String commentId);
  Future<Post?> publicPost(String id);
  Future<void> reactToComment(String commentId, int value,
      {String reaction = 'heart'});
  /// آخر [limit] رسالة (من الأقدم للأحدث). مع [before] تُجلب الرسائل الأقدم من هذا الوقت.
  Future<List<ChatMessage>> thread(String otherId,
      {DateTime? before, int limit = 60});
  Future<void> sendMessage(String toId, String text,
      {String? replyTo,
      bool whisper = false,
      DateTime? expiresAt});
  Future<void> pinMessage(String id, bool pin);
  Future<void> markWhisperSeen(String id);
  Future<Map<String, List<MessageReaction>>> messageReactions(List<String> ids);
  Future<void> reactToMessage(String id, String reaction);
  Future<String?> chatTheme(String otherId);
  Future<void> setChatTheme(String otherId, String theme);
  Future<void> sendMedia(String toId, Uint8List bytes, String mimeType,
      {required String type,
      int? secs,
      String? replyTo,
      bool whisper = false,
      DateTime? expiresAt});
  Future<void> editMessage(String id, String text);
  Future<void> deleteMessage(String id);
  Future<void> markThreadRead(String otherId);
  Future<void> markNotificationsRead();
  Future<Set<String>> followingIds();
  Future<void> setFollow(String userId, bool follow);
  Future<List<StoryGroup>> stories();
  Future<void> addStory(
    String text, {
    String? imageUrl,
    double? textDx,
    double? textDy,
    double? textScale,
    int? bgColor,
    String? textFont,
    int? textColor,
  });
  Future<void> deleteStory(String id);
  Future<void> markStoryViewed(String id);
  Future<void> reactToStory(String id, String? emoji);
  Future<List<StoryViewerInfo>> storyViewers(String id);
  Future<StoryPrivacy> storyPrivacy();
  Future<void> setStoryMode(String mode);
  Future<void> setStoryAllowed(List<String> ids);
  Future<void> setStoryExcluded(List<String> ids);
  Future<void> setStoriesHidden(String userId, bool hidden);
  Future<List<AppUser>> hiddenStoryUsers();
  Future<Post?> postById(String id);
  Future<String?> uploadPostImage(Uint8List bytes, String mimeType);
  Future<List<AppUser>> searchUsers(String query);
}

/// البحث الشامل: أشخاص، مجتمعات، منشورات، كلمات مفتاحية.
abstract class SearchRepository {
  Future<List<AppUser>> people(String query);
  Future<List<Community>> communities(String query);

  /// المجموعات داخل المجتمعات (بالاسم أو الوصف).
  Future<List<GroupHit>> groups(String query);

  /// كل المجتمعات المتاحة (لصفحة الاستكشاف).
  Future<List<Community>> allCommunities();
  Future<List<Post>> posts(String query);
  Future<List<KeywordHit>> keywords(String query);
}

/// المجتمعات ومجموعاتها المتخصصة.
abstract class CommunityRepository {
  Future<bool> isMember(String communityId);

  /// انضمام/مغادرة المجتمع (المغادرة تخرجني من مجموعاته).
  Future<void> setMembership(String communityId, bool join);
  Future<List<CommunityGroup>> groups(String communityId);
  Future<void> createGroup(String communityId,
      {required String name,
      String description = '',
      GroupPrivacy privacy = GroupPrivacy.public});
  Future<void> updateGroup(String id,
      {String? name, String? description, GroupPrivacy? privacy});
  Future<void> deleteGroup(String id);

  /// يعيد حالتي بعد الطلب: member (مجموعة عامة) أو pending (خاصة).
  Future<GroupStatus> joinGroup(String id);
  Future<void> leaveGroup(String id);
  Future<List<AppUser>> groupRequests(String id);
  Future<void> respondRequest(String groupId, String userId, bool accept);

  // منشورات المجموعة
  Future<List<GroupPost>> groupPosts(String groupId);
  Future<void> createGroupPost(String groupId,
      {required GroupPostKind kind,
      String title = '',
      String body = '',
      List<String> options = const []});
  Future<void> deleteGroupPost(String postId);
  Future<void> votePoll(String postId, int option);
  Future<List<GroupReply>> groupReplies(String postId);
  Future<void> addGroupReply(String postId, String body);
}

/// تنفيذ فارغ يُستخدم عند عدم ضبط Supabase.
class NoopSocialRepository implements SocialRepository {
  @override
  Future<void> setReaction(String postId, String? reaction,
      {int level = 1}) async {}
  @override
  Future<List<PostComment>> comments(String postId) async => const [];
  @override
  Future<void> addComment(String postId, String text,
      {String? parentId}) async {}
  @override
  Future<void> reactToComment(String commentId, int value,
      {String reaction = 'heart'}) async {}
  @override
  Future<void> reportComment(String commentId, String reason) async {}
  @override
  Future<void> editComment(String commentId, String text) async {}
  @override
  Future<void> deleteComment(String commentId) async {}
  @override
  Future<Post?> publicPost(String id) async => null;
  @override
  Future<List<ChatMessage>> thread(String otherId,
          {DateTime? before, int limit = 60}) async =>
      const [];
  @override
  Future<void> sendMessage(String toId, String text,
      {String? replyTo,
      bool whisper = false,
      DateTime? expiresAt}) async {}
  @override
  Future<void> pinMessage(String id, bool pin) async {}
  @override
  Future<void> markWhisperSeen(String id) async {}
  @override
  Future<Map<String, List<MessageReaction>>> messageReactions(
          List<String> ids) async =>
      const {};
  @override
  Future<void> reactToMessage(String id, String reaction) async {}
  @override
  Future<String?> chatTheme(String otherId) async => null;
  @override
  Future<void> setChatTheme(String otherId, String theme) async {}
  @override
  Future<void> sendMedia(String toId, Uint8List bytes, String mimeType,
      {required String type,
      int? secs,
      String? replyTo,
      bool whisper = false,
      DateTime? expiresAt}) async {}
  @override
  Future<void> editMessage(String id, String text) async {}
  @override
  Future<void> deleteMessage(String id) async {}
  @override
  Future<void> markThreadRead(String otherId) async {}
  @override
  Future<void> markNotificationsRead() async {}
  @override
  Future<Set<String>> followingIds() async => const {};
  @override
  Future<void> setFollow(String userId, bool follow) async {}
  @override
  Future<List<StoryGroup>> stories() async => const [];
  @override
  Future<void> addStory(
    String text, {
    String? imageUrl,
    double? textDx,
    double? textDy,
    double? textScale,
    int? bgColor,
    String? textFont,
    int? textColor,
  }) async {}
  @override
  Future<void> deleteStory(String id) async {}
  @override
  Future<void> markStoryViewed(String id) async {}
  @override
  Future<void> reactToStory(String id, String? emoji) async {}
  @override
  Future<List<StoryViewerInfo>> storyViewers(String id) async => const [];
  @override
  Future<StoryPrivacy> storyPrivacy() async => const StoryPrivacy();
  @override
  Future<void> setStoryMode(String mode) async {}
  @override
  Future<void> setStoryAllowed(List<String> ids) async {}
  @override
  Future<void> setStoryExcluded(List<String> ids) async {}
  @override
  Future<void> setStoriesHidden(String userId, bool hidden) async {}
  @override
  Future<List<AppUser>> hiddenStoryUsers() async => const [];
  @override
  Future<Post?> postById(String id) async => null;
  @override
  Future<String?> uploadPostImage(Uint8List bytes, String mimeType) async =>
      null;
  @override
  Future<List<AppUser>> searchUsers(String query) async => const [];
}
