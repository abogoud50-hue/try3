import '../../../app_studio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/theme_x.dart';
import '../../../core/utils/arabic_numbers.dart';
import '../../../core/widgets/maram_logo.dart';
import '../../../data/providers.dart';
import '../application/feed_notifier.dart';
import 'widgets/composer_card.dart';
import 'widgets/post_card.dart';
import 'widgets/stories_row.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  /// يكبر شريط العنوان تلقائياً مع تكبير الشعار من الاستوديو.
  static double _barHeight(AppCfg cfg) {
    final h = 38 * cfg.dbl('logoScale') + 26;
    return h > 64 ? h : 64;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final feed = ref.watch(feedProvider);
    final unread = ref
            .watch(notificationsProvider)
            .valueOrNull
            ?.where((n) => !n.isRead)
            .length ??
        0;

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () => ref.read(feedProvider.notifier).refresh(),
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            ValueListenableBuilder<AppCfg>(
              valueListenable: AppStudio.config,
              builder: (context, cfg, _) => SliverAppBar(
              floating: true,
              snap: true,
              toolbarHeight: _barHeight(cfg),
              title: const MaramLogo(size: 38),
              actions: [
                IconButton(
                  onPressed: () => context.push(AppRoutes.notifications),
                  icon: Badge(
                    isLabelVisible: unread > 0,
                    label: Text(toArabicDigits(unread)),
                    child: const Icon(Icons.notifications_none_rounded, size: 28),
                  ),
                ),
                const SizedBox(width: 8),
              ],
            ),
            ),
            const SliverToBoxAdapter(child: ComposerCard()),
            const SliverToBoxAdapter(child: StoriesRow()),
            feed.when(
              loading: () => const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 64),
                  child: Center(child: CircularProgressIndicator()),
                ),
              ),
              error: (e, _) => SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    children: [
                      Text('تعذّر تحميل المنشورات', style: context.textStyles.titleMedium),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: () => ref.invalidate(feedProvider),
                        child: const Text('إعادة المحاولة'),
                      ),
                    ],
                  ),
                ),
              ),
              data: (posts) => SliverList.separated(
                itemCount: posts.length,
                separatorBuilder: (context, i) => ValueListenableBuilder<AppCfg>(
                  valueListenable: AppStudio.config,
                  builder: (context, c, _) =>
                      SizedBox(height: c.flag('postFlat') ? 0 : 12),
                ),
                itemBuilder: (context, i) => PostCard(
                  post: posts[i],
                  onLike: () =>
                      ref.read(feedProvider.notifier).toggleLike(posts[i].id),
                ),
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 96)),
          ],
        ),
      ),
    );
  }
}
