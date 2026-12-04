import '../models/app_notification.dart';
import '../models/app_user.dart';
import '../models/conversation.dart';
import '../models/post.dart';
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
  Future<List<Post>> fetchFeed() async {
    await _latency(500);
    return MockData.feed();
  }

  @override
  Future<Post> create(String text,
      {String visibility = 'public', String? imageUrl}) async {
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
}
