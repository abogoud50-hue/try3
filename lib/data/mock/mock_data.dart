import '../models/app_notification.dart';
import '../models/app_user.dart';
import '../models/conversation.dart';
import '../models/post.dart';
import '../models/trending_topic.dart';

/// بيانات تجريبية لعرض الواجهة فقط. تُحذف عند ربط قاعدة البيانات.
class MockData {
  const MockData._();

  static const AppUser me = AppUser(
    id: 'me',
    name: 'مستخدم تجريبي',
    handle: 'demo_user',
    colorValue: 0xFF6A3DF0,
    bio: 'أكتب أفكاري وأشارك لحظاتي ✨',
  );

  static const List<AppUser> users = [
    AppUser(id: 'u1', name: 'سارة العتيبي', handle: 'sara', colorValue: 0xFFE0457B),
    AppUser(id: 'u2', name: 'خالد الشمري', handle: 'khaled', colorValue: 0xFF2F80ED),
    AppUser(id: 'u3', name: 'نورة القحطاني', handle: 'noura', colorValue: 0xFF9B51E0),
    AppUser(id: 'u4', name: 'فهد الدوسري', handle: 'fahad', colorValue: 0xFF0E9F6E),
    AppUser(id: 'u5', name: 'ريم الحربي', handle: 'reem', colorValue: 0xFFF2994A),
    AppUser(id: 'u6', name: 'عبدالله المطيري', handle: 'abdullah', colorValue: 0xFF3B5BDB),
  ];

  static List<Post> feed() {
    final now = DateTime.now();
    return [
      Post(
        id: 'p1',
        author: users[0],
        text: 'بدأت اليوم أول خطوة في مشروعي الذي أحلم به منذ سنتين. '
            'الخطوة الصغيرة أفضل من انتظار اللحظة المثالية 🌱',
        createdAt: now.subtract(const Duration(minutes: 12)),
        likes: 248,
        comments: 31,
      ),
      Post(
        id: 'p2',
        author: users[1],
        text: 'أجمل ما في السفر أنه يعلّمك كم أنت قادر على التأقلم. '
            'من يشاركني أفضل وجهة زرتها هذا العام؟ ✈️',
        createdAt: now.subtract(const Duration(hours: 1, minutes: 20)),
        likes: 1210,
        comments: 96,
        myReaction: 'heart',
        reactions: {'heart': 900, 'laugh': 210, 'wow': 100},
      ),
      Post(
        id: 'p3',
        author: users[2],
        text: 'قهوة الصباح، دفتر الملاحظات، وخطة اليوم. هكذا يبدأ يوم منتج ☕',
        createdAt: now.subtract(const Duration(hours: 3)),
        likes: 87,
        comments: 9,
      ),
      Post(
        id: 'p4',
        author: users[3],
        text: 'تعلّمت اليوم أن الاستمرار أهم من الحماس. '
            'ثلاثون يوماً متتالية من التمرين وما زلت أكمل 💪',
        createdAt: now.subtract(const Duration(hours: 6)),
        likes: 532,
        comments: 44,
      ),
      Post(
        id: 'p5',
        author: users[4],
        text: 'كتاب هذا الأسبوع غيّر نظرتي للوقت. '
            'اقترحوا عليّ كتاباً آخر بنفس الروح 📚',
        createdAt: now.subtract(const Duration(days: 1, hours: 2)),
        likes: 164,
        comments: 52,
      ),
    ];
  }

  static const List<TrendingTopic> trending = [
    TrendingTopic(tag: '#البداية', posts: 18400),
    TrendingTopic(tag: '#رحلة_الصباح', posts: 9300),
    TrendingTopic(tag: '#تحدي_٣٠_يوم', posts: 5120),
    TrendingTopic(tag: '#قراءة_اليوم', posts: 2780),
    TrendingTopic(tag: '#مشاريع_صغيرة', posts: 1240),
  ];

  static const List<Conversation> conversations = [
    Conversation(
      id: 'c1',
      user: AppUser(id: 'u1', name: 'سارة العتيبي', handle: 'sara', colorValue: 0xFFE0457B),
      lastMessage: 'ممتاز، نتكلم بعد قليل إن شاء الله',
      time: 'الآن',
      unread: 2,
    ),
    Conversation(
      id: 'c2',
      user: AppUser(id: 'u2', name: 'خالد الشمري', handle: 'khaled', colorValue: 0xFF2F80ED),
      lastMessage: 'أرسلت لك صور الرحلة',
      time: 'قبل ٢٠ د',
      unread: 1,
    ),
    Conversation(
      id: 'c3',
      user: AppUser(id: 'u3', name: 'نورة القحطاني', handle: 'noura', colorValue: 0xFF9B51E0),
      lastMessage: 'شكراً على النصيحة 🌷',
      time: 'قبل ٣ س',
    ),
    Conversation(
      id: 'c4',
      user: AppUser(id: 'u4', name: 'فهد الدوسري', handle: 'fahad', colorValue: 0xFF0E9F6E),
      lastMessage: 'نلتقي في التمرين غداً؟',
      time: 'أمس',
    ),
  ];

  static List<AppNotification> notifications() {
    final now = DateTime.now();
    return [
      AppNotification(
        id: 'n1',
        user: users[0],
        type: NotificationType.like,
        text: 'أعجبها منشورك',
        createdAt: now.subtract(const Duration(minutes: 5)),
      ),
      AppNotification(
        id: 'n2',
        user: users[1],
        type: NotificationType.comment,
        text: 'علّق على منشورك: فكرة رائعة!',
        createdAt: now.subtract(const Duration(minutes: 48)),
      ),
      AppNotification(
        id: 'n3',
        user: users[2],
        type: NotificationType.follow,
        text: 'بدأت بمتابعتك',
        createdAt: now.subtract(const Duration(hours: 4)),
        isRead: true,
      ),
      AppNotification(
        id: 'n4',
        user: users[4],
        type: NotificationType.mention,
        text: 'ذكرتك في منشور',
        createdAt: now.subtract(const Duration(days: 1)),
        isRead: true,
      ),
    ];
  }
}
