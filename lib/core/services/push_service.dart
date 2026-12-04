import 'package:flutter_riverpod/flutter_riverpod.dart';

/// واجهة الإشعارات الفورية. المرحلة القادمة: تنفيذ FCM وتبديل المزوّد أدناه.
abstract class PushService {
  Future<void> initialize();
  Future<String?> deviceToken();
}

class NoopPushService implements PushService {
  @override
  Future<void> initialize() async {}

  @override
  Future<String?> deviceToken() async => null;
}

final pushServiceProvider = Provider<PushService>((ref) => NoopPushService());
