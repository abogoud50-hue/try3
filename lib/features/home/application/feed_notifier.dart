import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/models/post.dart';
import '../../../data/providers.dart';

class FeedNotifier extends AsyncNotifier<List<Post>> {
  @override
  Future<List<Post>> build() => ref.watch(postRepositoryProvider).fetchFeed();

  Future<void> addPost(
    String text, {
    String visibility = 'public',
    String? imageUrl,
    String imageRatio = 'auto',
  }) async {
    final created = await ref.read(postRepositoryProvider).create(
          text,
          visibility: visibility,
          imageUrl: imageUrl,
          imageRatio: imageRatio,
        );
    final current = state.valueOrNull ?? const <Post>[];
    state = AsyncData([created, ...current]);
  }

  void toggleLike(String id) {
    final current = state.valueOrNull;
    if (current == null) return;
    var nowLiked = false;
    state = AsyncData([
      for (final p in current)
        if (p.id == id)
          () {
            nowLiked = !p.isLiked;
            return p.copyWith(
              isLiked: nowLiked,
              likes: p.isLiked ? p.likes - 1 : p.likes + 1,
            );
          }()
        else
          p,
    ]);
    ref.read(socialRepositoryProvider).setLike(id, nowLiked).catchError((_) {});
  }

  /// إخفاء منشور من الخلاصة محلياً.
  void hide(String id) {
    final current = state.valueOrNull;
    if (current == null) return;
    state = AsyncData([for (final p in current) if (p.id != id) p]);
  }

  /// تغيير خصوصية منشوري (للجميع / الأصدقاء).
  Future<void> setVisibility(String id, String visibility) async {
    await ref.read(postRepositoryProvider).setVisibility(id, visibility);
    final current = state.valueOrNull;
    if (current == null) return;
    state = AsyncData([
      for (final p in current)
        if (p.id == id) p.copyWith(visibility: visibility) else p,
    ]);
  }

  Future<void> deletePost(String id) async {
    await ref.read(postRepositoryProvider).deletePost(id);
    hide(id);
  }

  void bumpComments(String id, [int by = 1]) {
    final current = state.valueOrNull;
    if (current == null) return;
    state = AsyncData([
      for (final p in current)
        if (p.id == id) p.copyWith(comments: p.comments + by < 0 ? 0 : p.comments + by) else p,
    ]);
  }

  Future<void> refresh() async {
    ref.invalidateSelf();
    await future;
  }
}

final feedProvider =
    AsyncNotifierProvider<FeedNotifier, List<Post>>(FeedNotifier.new);
