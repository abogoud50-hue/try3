/// بيانات مشروع Firebase للإشعارات (FCM). من Firebase Console:
/// Project settings ← General ← Your apps ← (Android أو Web) ← Config.
/// هذه المفاتيح عامة (ليست أسراراً). اتركها كما هي لتعطيل إشعارات الهاتف.
class FirebaseConfig {
  const FirebaseConfig._();

  static const apiKey = 'YOUR-API-KEY';
  static const appId = 'YOUR-APP-ID';
  static const messagingSenderId = 'YOUR-SENDER-ID';
  static const projectId = 'YOUR-PROJECT-ID';

  /// للويب فقط: Project settings ← Cloud Messaging ← Web Push certificates.
  static const webVapidKey = 'YOUR-WEB-VAPID-KEY';

  static bool get isConfigured =>
      !apiKey.startsWith('YOUR-') &&
      !appId.startsWith('YOUR-') &&
      !projectId.startsWith('YOUR-');
}
