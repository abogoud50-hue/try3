import '../../../app_studio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/theme_x.dart';
import '../../../core/utils/tab_refresh.dart';
import '../../../core/widgets/app_logo.dart';
import '../../../data/providers.dart';
import '../application/feed_notifier.dart';
import 'widgets/composer_card.dart';
import 'widgets/post_card.dart';
import 'widgets/stories_row.dart';
import 'widgets/top_bar_actions.dart';
import '../../../core/widgets/motion.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final _refreshKey = GlobalKey<RefreshIndicatorState>();
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    homeReselect.addListener(_onReselect);
  }

  @override
  void dispose() {
    homeReselect.removeListener(_onReselect);
    _scroll.dispose();
    super.dispose();
  }

  /// ضغطتان على أيقونة الرئيسية: صعود لأعلى + تحديث ظاهر.
  Future<void> _onReselect() async {
    if (_scroll.hasClients && _scroll.offset > 0) {
      await _scroll.animateTo(0,
          duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    }
    _refreshKey.currentState?.show();
  }

  /// يكبر شريط العنوان تلقائياً مع تكبير الشعار من الاستوديو.
  static double _barHeight(AppCfg cfg) {
    final h = 38 * cfg.dbl('logoScale') + 26;
    return h > 64 ? h : 64;
  }

  @override
  Widget build(BuildContext context) {
    final feed = ref.watch(feedProvider);

    return Scaffold(
      body: RefreshIndicator(
        key: _refreshKey,
        onRefresh: () async {
          ref.invalidate(storiesProvider);
          await ref.read(feedProvider.notifier).refresh();
        },
        child: CustomScrollView(
          controller: _scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            ValueListenableBuilder<AppCfg>(
              valueListenable: AppStudio.config,
              builder: (context, cfg, _) => SliverAppBar(
              floating: true,
              snap: true,
              toolbarHeight: _barHeight(cfg),
              title: const AppLogo(size: 38),
              actions: [
                TopBarActions(cfg: cfg),
                const SizedBox(width: 8),
              ],
            ),
            ),
            const SliverToBoxAdapter(child: ComposerCard()),
            const SliverToBoxAdapter(child: StoriesRow()),
            feed.when(
              loading: () => const SliverToBoxAdapter(
                child: PostSkeletonList(),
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
                  builder: (context, c, _) {
                    // النمط المسطّح له خطه الخاص أسفل كل منشور
                    if (c.flag('postFlat')) return const SizedBox.shrink();
                    if (!c.flag('postDivider')) return SizedBox(height: c.dbl('postGap'));
                    return Padding(
                      padding: EdgeInsets.symmetric(vertical: c.dbl('postGap') / 2),
                      child: Divider(height: 1, thickness: 1, color: context.hairline),
                    );
                  },
                ),
                itemBuilder: (context, i) => PostEntrance(
                  key: ValueKey(posts[i].id),
                  id: posts[i].id,
                  index: i,
                  child: PostCard(
                    post: posts[i],
                    onReact: (r, l) => ref
                        .read(feedProvider.notifier)
                        .react(posts[i].id, r, l),
                  ),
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
