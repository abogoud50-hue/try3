import '../../../core/widgets/loading_badge.dart';
import '../../../app_studio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/services/push_service.dart';

import '../../../core/icons/app_icons.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/theme_x.dart';
import '../../../core/utils/tab_refresh.dart';
import '../../../core/widgets/app_logo.dart';
import '../../../data/providers.dart';
import '../../../data/models/post.dart';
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
    WidgetsBinding.instance.addPostFrameCallback((_) => _askPush());
  }

  /// مرة واحدة: نشرح فائدة الإشعارات ثم نطلب الإذن من المستخدم.
  Future<void> _askPush() async {
    try {
      final svc = ref.read(pushServiceProvider);
      if (await svc.isGranted()) {
        await svc.registerToken();
        return;
      }
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool('push_asked') == true || !mounted) return;
      await prefs.setBool('push_asked', true);
      final yes = await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
          title: const Text('تفعيل الإشعارات؟'),
          content: const Text(
              'لتصلك إشعارات الرسائل والتطابقات في بوح حتى والتطبيق مغلق.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(d, false),
                child: const Text('لاحقاً')),
            FilledButton(
                onPressed: () => Navigator.pop(d, true),
                child: const Text('تفعيل')),
          ],
        ),
      );
      if (yes == true) await svc.requestPermission();
    } catch (_) {}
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
              // زر القائمة (ثلاثة خطوط) بجانب الشعار؛ الشعار يتأخر قليلاً لليسار
              leading: IconButton(
                tooltip: 'القائمة',
                icon: const Icon(Icons.menu_rounded),
                onPressed: () => _openMenu(context),
              ),
              leadingWidth: 48,
              titleSpacing: 4,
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
 skipLoadingOnReload: true,
              loading: () => const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 48),
                  child: Center(child: LoadingBadge()),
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
              data: (posts) {
                final me = ref.watch(currentUserProvider).id;
                final others = posts.where((p) => p.author.id != me);
                final following =
                    ref.watch(followingIdsProvider).valueOrNull;
                final empty = others.isEmpty;
                return SliverMainAxisGroup(slivers: [
                  _postsList(posts),
                  if (empty)
                    SliverToBoxAdapter(
                      child: _EmptyFeed(
                        noFollowing: following != null && following.isEmpty,
                      ),
                    ),
                ]);
              },
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 96)),
          ],
        ),
      ),
    );
  }

  void _openMenu(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.favorite_border_rounded),
              title: const Text('بوح'),
              subtitle: const Text('أرسل رغبة تواصل أو اعتراف بسرية'),
              onTap: () {
                Navigator.of(sheet).pop();
                context.push(AppRoutes.bawh);
              },
            ),
            ListTile(
              leading: const Icon(Icons.send_rounded),
              title: const Text('مرسال'),
              onTap: () {
                Navigator.of(sheet).pop();
                context.push(AppRoutes.mursal);
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Widget _postsList(List<Post> posts) => SliverList.separated(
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
              );
}

class _EmptyFeed extends StatelessWidget {
  const _EmptyFeed({required this.noFollowing});

  final bool noFollowing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 40, 32, 16),
      child: Column(
        children: [
          Text(
            noFollowing
                ? 'لا توجد منشورات لك، تابع الأشخاص أو انضم إلى المجتمعات لرؤية المحتوى'
                : 'لا توجد منشورات جديدة ممّن تتابعهم بعد',
            textAlign: TextAlign.center,
            style: context.textStyles.titleMedium?.copyWith(
              color: context.muted,
              height: 1.6,
            ),
          ),
          if (noFollowing) ...[
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: () => context.go(AppRoutes.explore),
              icon: const AppIcon(Icons.add_rounded),
              label: const Text('اطّلع'),
            ),
          ],
        ],
      ),
    );
  }
}
