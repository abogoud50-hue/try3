import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/models/post.dart';
import '../../../data/providers.dart';
import '../../home/application/feed_notifier.dart';

/// منشورات المستخدم الحالي لصفحة الملف الشخصي.
class MyPostsNotifier extends AsyncNotifier<List<Post>> {
  @override
  Future<List<Post>> build() {
    // يُعاد التحميل فقط عند إضافة منشور جديد (تغيّر عدد منشورات الصفحة الرئيسية).
    ref.watch(feedProvider.select((a) => a.valueOrNull?.length));
    return ref.watch(profileRepositoryProvider).myPosts();
  }

  void setVisibilityLocal(String id, String visibility) {
    final current = state.valueOrNull;
    if (current == null) return;
    state = AsyncData([
      for (final p in current)
        if (p.id == id) p.copyWith(visibility: visibility) else p,
    ]);
  }

  void react(String id, String? reaction, [int level = 1]) {
    final current = state.valueOrNull;
    if (current == null) return;
    state = AsyncData([
      for (final p in current) if (p.id == id) p.withReaction(reaction, level) else p,
    ]);
    ref
        .read(socialRepositoryProvider)
        .setReaction(id, reaction, level: level)
        .catchError((_) {});
  }
}

final myPostsProvider =
    AsyncNotifierProvider<MyPostsNotifier, List<Post>>(MyPostsNotifier.new);
