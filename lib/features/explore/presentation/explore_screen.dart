import '../../../core/config/features.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/open_profile.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/theme_x.dart';
import '../../../core/utils/arabic_numbers.dart';
import '../../../core/utils/ui.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../data/models/app_user.dart';
import '../../../data/models/community.dart';
import '../../../data/providers.dart';
import '../../home/application/feed_notifier.dart';
import '../../communities/presentation/community_screen.dart';
import '../../../core/icons/app_icons.dart';
import '../../../core/widgets/drop.dart';
import '../../../core/widgets/elastic.dart';

/// تصنيفات الاستكشاف بالترتيب: الكل / الأشخاص / المجتمعات.
enum _ExploreTab {
  all('الكل'),
  people('الأشخاص'),
  communities('المجتمعات');

  const _ExploreTab(this.label);
  final String label;
}

class ExploreScreen extends ConsumerStatefulWidget {
  const ExploreScreen({super.key});

  @override
  ConsumerState<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends ConsumerState<ExploreScreen> {
  _ExploreTab _tab = _ExploreTab.all;

  Future<void> _toggle(String id, bool follow) async {
    try {
      await ref.read(socialRepositoryProvider).setFollow(id, follow);
    } catch (_) {}
    ref.invalidate(followingIdsProvider);
    ref.invalidate(storiesProvider);
    ref.invalidate(feedProvider);
  }

  Widget _loading() => const SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 48),
          child: Center(child: CircularProgressIndicator()),
        ),
      );

  Widget _empty(String text) => SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 32),
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: context.textStyles.bodyLarge?.copyWith(color: context.muted),
          ),
        ),
      );

  List<Widget> _peopleSlivers(
      AsyncValue<List<AppUser>> people, Set<String> following) {
    return people.when(
      loading: () => [_loading()],
      error: (e, _) => [_empty('تعذّر تحميل الأشخاص')],
      data: (list) => list.isEmpty
          ? [_empty('لا يوجد أشخاص لعرضهم الآن')]
          : [
              SliverList.builder(
                itemCount: list.length,
                itemBuilder: (context, i) {
                  final user = list[i];
                  final followed = following.contains(user.id);
                  return ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                    leading: UserAvatar(user: user, openProfile: true),
                    onTap: () => openUserProfile(context, user),
                    title: Text(
                      user.name,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    subtitle: !kShowHandle
                        ? null
                        : Text('@${user.handle}',
                            textDirection: TextDirection.ltr),
                    trailing: DropFollowButton(
                      following: followed,
                      onTap: () => _toggle(user.id, !followed),
                    ),
                  );
                },
              ),
            ],
    );
  }

  List<Widget> _communitySlivers(AsyncValue<List<Community>> communities) {
    return communities.when(
      loading: () => [_loading()],
      error: (e, _) => [_empty('تعذّر تحميل المجتمعات')],
      data: (list) => list.isEmpty
          ? [_empty('لا توجد مجتمعات متاحة الآن')]
          : [
              SliverList.builder(
                itemCount: list.length,
                itemBuilder: (context, i) => _CommunityTile(community: list[i]),
              ),
            ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final following =
        ref.watch(followingIdsProvider).valueOrNull ?? const <String>{};
    final people = ref.watch(explorePeopleProvider);
    final communities = ref.watch(exploreCommunitiesProvider);

    final showPeople = _tab != _ExploreTab.communities;
    final showCommunities = _tab != _ExploreTab.people;
    final both = _tab == _ExploreTab.all;

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(explorePeopleProvider);
          ref.invalidate(exploreCommunitiesProvider);
          ref.invalidate(followingIdsProvider);
        },
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            const SliverAppBar(floating: true, title: Text('استكشف')),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TextField(
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => showSoon(context, 'البحث'),
                  decoration: const InputDecoration(
                    hintText: 'ابحث عن أشخاص أو مجتمعات',
                    prefixIcon: AppIcon(Icons.search_rounded),
                  ),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: ElasticTabsBar(
                  index: _tab.index,
                  height: 40,
                  fontSize: 14,
                  onChanged: (i) => setState(() => _tab = _ExploreTab.values[i]),
                  labels: [for (final t in _ExploreTab.values) Text(t.label)],
                ),
              ),
            ),
            if (showPeople) ...[
              if (both) const SliverToBoxAdapter(child: _SectionTitle('الأشخاص')),
              ..._peopleSlivers(people, following),
            ],
            if (showCommunities) ...[
              if (both)
                const SliverToBoxAdapter(child: _SectionTitle('المجتمعات')),
              ..._communitySlivers(communities),
            ],
            const SliverToBoxAdapter(child: SizedBox(height: 96)),
          ],
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
      child: Text(
        title,
        style: context.textStyles.titleMedium
            ?.copyWith(fontWeight: FontWeight.w900),
      ),
    );
  }
}

class _CommunityIcon extends StatelessWidget {
  const _CommunityIcon({required this.radius});

  final double radius;

  @override
  Widget build(BuildContext context) => CircleAvatar(
        radius: radius,
        backgroundColor: context.colors.primary.withAlpha(28),
        child: AppIcon(Icons.groups_2_rounded,
            size: radius, color: context.colors.primary),
      );
}

class _CommunityTile extends StatelessWidget {
  const _CommunityTile({required this.community});

  final Community community;

  @override
  Widget build(BuildContext context) {
    final c = community;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      leading: const _CommunityIcon(radius: 24),
      title: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w800)),
      subtitle: Text(
        c.description.isEmpty
            ? '${toArabicDigits(c.members)} عضو'
            : '${toArabicDigits(c.members)} عضو • ${c.description}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => CommunityScreen(community: c),
      )),
    );
  }
}
