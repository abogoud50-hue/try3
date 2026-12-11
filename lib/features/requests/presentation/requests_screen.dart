import '../../../core/config/features.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/elastic.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app_studio.dart';
import '../../../core/theme/theme_x.dart';
import '../../../core/utils/arabic_numbers.dart';
import '../../../core/widgets/open_profile.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../data/models/app_user.dart';
import '../../../data/providers.dart';
import '../../home/application/feed_notifier.dart';
import '../../profile/presentation/friend_requests_screen.dart';
import '../../../core/widgets/loop_tabs.dart';
import '../../../core/widgets/drop.dart';

/// شاشة الطلبات: قسم «المتابعات» (مع رد المتابعة) وقسم «طلبات الصداقة»
/// (قبول / رفض). ظهور كل قسم يتحكم به استوديو التخصيص.
class RequestsScreen extends ConsumerWidget {
  const RequestsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final followersCount = ref.watch(followersProvider).valueOrNull?.length ?? 0;
    final requestsCount =
        ref.watch(incomingRequestsProvider).valueOrNull?.length ?? 0;

    String label(String t, int n) => n > 0 ? '$t (${toArabicDigits(n)})' : t;

    return ValueListenableBuilder<AppCfg>(
      valueListenable: AppStudio.config,
      builder: (context, cfg, _) {
        var showFollowers = cfg.flag('reqTabFollowers');
        var showFriends = cfg.flag('reqTabFriends');
        if (!showFollowers && !showFriends) {
          showFollowers = showFriends = true; // لا نترك الشاشة فارغة
        }
        final tabs = <Tab>[
          if (showFollowers) Tab(text: label('المتابعات', followersCount)),
          if (showFriends) Tab(text: label('طلبات الصداقة', requestsCount)),
        ];
        final views = <Widget>[
          if (showFollowers) const _FollowersList(),
          if (showFriends) const FriendRequestsList(),
        ];
        return DefaultTabController(
          key: ValueKey(tabs.length),
          length: tabs.length,
          child: Scaffold(
            appBar: AppBar(
              title: const Text('الطلبات'),
              bottom: tabs.length > 1
                  ? PreferredSize(
                      preferredSize: const Size.fromHeight(56),
                      child: Builder(
                        builder: (ctx) => Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: ElasticControllerTabs(
                            controller: DefaultTabController.of(ctx),
                            labels: [for (final t in tabs) Text(t.text ?? '')],
                            fontSize: 14,
                          ),
                        ),
                      ),
                    )
                  : null,
            ),
            body: LoopTabBarView(children: views),
          ),
        );
      },
    );
  }
}

class _FollowersList extends ConsumerStatefulWidget {
  const _FollowersList();

  @override
  ConsumerState<_FollowersList> createState() => _FollowersListState();
}

class _FollowersListState extends ConsumerState<_FollowersList> {
  final Set<String> _busy = {};

  Future<void> _toggle(AppUser u, bool follow) async {
    if (_busy.contains(u.id)) return;
    setState(() => _busy.add(u.id));
    try {
      await ref.read(socialRepositoryProvider).setFollow(u.id, follow);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذّر تنفيذ العملية')),
        );
      }
    }
    ref.invalidate(followingIdsProvider);
    ref.invalidate(storiesProvider);
    ref.invalidate(feedProvider);
    try {
      await ref.read(followingIdsProvider.future);
    } catch (_) {}
    if (mounted) setState(() => _busy.remove(u.id));
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(followersProvider);
    final following =
        ref.watch(followingIdsProvider).valueOrNull ?? const <String>{};

    return async.when(
 skipLoadingOnReload: true,
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, __) => Center(
        child: TextButton(
          onPressed: () => ref.invalidate(followersProvider),
          child: const Text('تعذّر التحميل، إعادة المحاولة'),
        ),
      ),
      data: (list) => RefreshIndicator(
        onRefresh: () => ref.refresh(followersProvider.future),
        child: list.isEmpty
            ? ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  const SizedBox(height: 140),
                  Center(
                    child: Text('لا يوجد متابعون بعد',
                        style: TextStyle(color: context.muted)),
                  ),
                ],
              )
            : ListView.builder(
                physics: const AlwaysScrollableScrollPhysics(),
                itemCount: list.length,
                itemBuilder: (context, i) {
                  final u = list[i];
                  final followed = following.contains(u.id);
                  final busy = _busy.contains(u.id);
                  return ListTile(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 20),
                    leading: UserAvatar(user: u, radius: 24, openProfile: true),
                    onTap: () => openUserProfile(context, u),
                    title: Text(u.name,
                        style: const TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: !kShowHandle ? null : Text('@${u.handle}',
                        textDirection: TextDirection.ltr,
                        textAlign: TextAlign.start),
                    trailing: DropFollowButton(
          following: followed,
          onTap: busy ? null : () => _toggle(u, !followed),
        ),
                  );
                },
              ),
      ),
    );
  }
}
