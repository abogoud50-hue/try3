import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/app_user.dart';
import '../../data/providers.dart';
import '../../features/profile/presentation/user_profile_screen.dart';

/// يفتح ملف مستخدم (معاينة) من أي مكان في التطبيق.
void openUserProfile(BuildContext context, AppUser user) {
  if (user.id.isEmpty) return;
  Navigator.of(context, rootNavigator: true).push(
    MaterialPageRoute(
      builder: (_) => UserProfileScreen(userId: user.id, preview: user),
    ),
  );
}

/// يفتح ملف مستخدم من اليوزر (مثل الذكر @user داخل النص).
Future<void> openProfileByHandle(BuildContext context, String handle) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final messenger = ScaffoldMessenger.maybeOf(context);
  final navigator = Navigator.of(context);
  String? id;
  try {
    id = await container.read(profileRepositoryProvider).userIdByHandle(handle);
  } catch (_) {}
  if (id == null) {
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('المستخدم غير موجود')));
    return;
  }
  navigator.push(
    MaterialPageRoute(builder: (_) => UserProfileScreen(userId: id!)),
  );
}
