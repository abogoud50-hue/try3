import 'dart:async';

import '../../../core/config/features.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/open_profile.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/theme_x.dart';
import '../../../core/utils/arabic_numbers.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../data/models/app_user.dart';
import '../../../data/models/community.dart';
import '../../../data/models/group_hit.dart';
import '../../../data/providers.dart';
import '../../home/application/feed_notifier.dart';
import '../../communities/presentation/community_screen.dart';
import '../../communities/presentation/group_screen.dart';
import '../../../core/icons/app_icons.dart';
import '../../../core/widgets/drop.dart';
import '../../../core/widgets/elastic.dart';
import '../../../core/widgets/app_logo.dart';
import '../../../app_studio.dart';

/// تصنيفات الاستكشاف بالترتيب: الكل / الأشخاص / المجتمعات.
enum _ExploreTab {
  all('الكل'),
  people('الأشخاص'),
  communities('المجتمعات');

  const _ExploreTab(this.label);
  final String label;
}

/// فلاتر البحث داخل الاستكشاف: الكل / الأشخاص / المجموعات / المجتمعات.
enum _SearchFilter {
  all('الكل'),
  people('الأشخاص'),
  groups('المجموعات'),
  communities('المجتمعات');

  const _SearchFilter(this.label);
  final String label;
}

class ExploreScreen extends ConsumerStatefulWidget {
  const ExploreScreen({super.key});

  @override
  ConsumerState<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends ConsumerState<ExploreScreen> {
  static const _previewCount = 3;

  _ExploreTab _tab = _ExploreTab.all;

  // ── البحث: مخفي افتراضياً، يظهر بالضغط على أيقونة البحث ──
  final _ctrl = TextEditingController();
  final _focus = FocusNode();
  Timer? _debounce;
  int _token = 0;
  bool _searching = false;
  _SearchFilter _filter = _SearchFilter.all;
  String _query = '';
  bool _busy = false;
  bool _failed = false;
  List<AppUser> _people = const [];
  List<GroupHit> _groups = const [];
  List<Community> _communities = const [];

  @override
  void dispose() {
    _debounce?.cancel();
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _openSearch() {
    setState(() {
      _searching = true;
      _filter = _SearchFilter.all;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  void _closeSearch() {
    _debounce?.cancel();
    _token++;
    _focus.unfocus();
    _ctrl.clear();
    setState(() {
      _searching = false;
      _query = '';
      _busy = false;
      _failed = false;
      _people = const [];
      _groups = const [];
      _communities = const [];
    });
  }

  void _onChanged(String text) {
    _debounce?.cancel();
    if (text.trim().isEmpty) {
      _token++;
      setState(() {
        _query = '';
        _busy = false;
        _failed = false;
        _people = const [];
        _groups = const [];
        _communities = const [];
      });
      return;
    }
    setState(() {}); // لتحديث زر المسح
    _debounce = Timer(const Duration(milliseconds: 350), _search);
  }

  Future<void> _search() async {
    _debounce?.cancel();
    final q = _ctrl.text.trim();
    if (q.isEmpty) return;
    final token = ++_token;
    setState(() {
      _query = q;
      _busy = true;
      _failed = false;
    });

    final repo = ref.read(searchRepositoryProvider);
    var failures = 0;
    Future<List<T>> safe<T>(Future<List<T>> f) async {
      try {
        return await f;
      } catch (_) {
        failures++;
        return <T>[];
      }
    }

    final fPeople = safe(repo.people(q));
    final fGroups = safe(repo.groups(q));
    final fCommunities = safe(repo.communities(q));
    final people = await fPeople;
    final groups = await fGroups;
    final communities = await fCommunities;

    if (!mounted || token != _token) return;
    setState(() {
      _people = people;
      _groups = groups;
      _communities = communities;
      _failed = failures == 3;
      _busy = false;
    });
  }

  void _openCommunity(Community c) => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => CommunityScreen(community: c)),
      );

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

  Widget _personTile(AppUser user, Set<String> following) {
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
          : Text('@${user.handle}', textDirection: TextDirection.ltr),
      trailing: DropFollowButton(
        following: followed,
        onTap: () => _toggle(user.id, !followed),
      ),
    );
  }

  Widget _groupTile(GroupHit hit) {
    final g = hit.group;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      leading: CircleAvatar(
        radius: 24,
        backgroundColor: context.colors.primary.withAlpha(28),
        child: AppIcon(Icons.workspaces_rounded,
            size: 22, color: context.colors.primary),
      ),
      title: Text(g.name, style: const TextStyle(fontWeight: FontWeight.w800)),
      subtitle: Text(
        g.description.isEmpty
            ? hit.community.name
            : '${hit.community.name} • ${g.description}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
            builder: (_) =>
                GroupScreen(community: hit.community, groupId: g.id)),
      ),
    );
  }

  /// نتائج البحث حسب الفلتر المختار.
  List<Widget> _searchSlivers(Set<String> following) {
    if (_query.isEmpty) {
      return [_empty('اكتب للبحث في الأشخاص والمجموعات والمجتمعات')];
    }
    if (_busy) return [_loading()];
    if (_failed) return [_empty('تعذّر تنفيذ البحث')];

    final people = <Widget>[for (final u in _people) _personTile(u, following)];
    final groups = <Widget>[for (final g in _groups) _groupTile(g)];
    final communities = <Widget>[
      for (final c in _communities) _CommunityTile(community: c)
    ];

    final List<Widget> rows;
    if (_filter == _SearchFilter.all) {
      rows = [];
      void section(_SearchFilter f, List<Widget> items) {
        if (items.isEmpty) return;
        rows.add(_SectionTitle(
          f.label,
          onMore: items.length > _previewCount
              ? () => setState(() => _filter = f)
              : null,
        ));
        rows.addAll(items.take(_previewCount));
      }

      section(_SearchFilter.people, people);
      section(_SearchFilter.groups, groups);
      section(_SearchFilter.communities, communities);
    } else {
      rows = switch (_filter) {
        _SearchFilter.people => people,
        _SearchFilter.groups => groups,
        _SearchFilter.communities => communities,
        _SearchFilter.all => const <Widget>[],
      };
    }
    if (rows.isEmpty) return [_empty('لا توجد نتائج لـ «$_query»')];
    return [SliverList.list(children: rows)];
  }

  /// زر بنفس مقاس أزرار الشريط العلوي في الرئيسية.
  Widget _barButton({
    required String tooltip,
    required IconData icon,
    required double size,
    required VoidCallback onPressed,
  }) =>
      IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: AppIcon(icon, size: size),
        padding: const EdgeInsets.all(8),
        constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
        visualDensity: VisualDensity.compact,
      );

  Widget _searchField() => SizedBox(
        height: 40,
        child: TextField(
          controller: _ctrl,
          focusNode: _focus,
          textInputAction: TextInputAction.search,
          textAlignVertical: TextAlignVertical.center,
          onChanged: _onChanged,
          onSubmitted: (_) => _search(),
          style: const TextStyle(fontSize: 15),
          decoration: InputDecoration(
            isDense: true,
            hintText: 'ابحث عن أشخاص، مجموعات، مجتمعات',
            hintStyle: TextStyle(fontSize: 14, color: context.muted),
            contentPadding: EdgeInsets.zero,
            prefixIcon: AppIcon(Icons.search_rounded,
                size: 20, color: context.muted),
            prefixIconConstraints:
                const BoxConstraints(minWidth: 40, minHeight: 40),
            suffixIcon: _ctrl.text.isEmpty
                ? null
                : IconButton(
                    onPressed: () {
                      _ctrl.clear();
                      _onChanged('');
                    },
                    icon: AppIcon(Icons.close_rounded,
                        size: 18, color: context.muted),
                    padding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                  ),
            suffixIconConstraints:
                const BoxConstraints(minWidth: 36, minHeight: 40),
          ),
        ),
      );

  List<Widget> _peopleSlivers(
      AsyncValue<List<AppUser>> people, Set<String> following) {
    return people.when(
 skipLoadingOnReload: true,
      loading: () => [_loading()],
      error: (e, _) => [_empty('تعذّر تحميل الأشخاص')],
      data: (list) => list.isEmpty
          ? [_empty('لا يوجد أشخاص لعرضهم الآن')]
          : [
              SliverList.builder(
                itemCount: list.length,
                itemBuilder: (context, i) => _personTile(list[i], following),
              ),
            ],
    );
  }

  List<Widget> _communitySlivers(AsyncValue<List<Community>> communities) {
    return communities.when(
 skipLoadingOnReload: true,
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

    return ValueListenableBuilder<AppCfg>(
      valueListenable: AppStudio.config,
      builder: (context, cfg, _) {
        final iconSize = cfg.dbl('topIconSize');
        return PopScope(
          // زر الرجوع يغلق البحث أولاً.
          canPop: !_searching,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop && _searching) _closeSearch();
          },
          child: Scaffold(
            body: RefreshIndicator(
              onRefresh: () async {
                if (_searching) {
                  await _search();
                  return;
                }
                ref.invalidate(explorePeopleProvider);
                ref.invalidate(exploreCommunitiesProvider);
                ref.invalidate(followingIdsProvider);
              },
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                slivers: [
                  SliverAppBar(
                    floating: true,
                    pinned: _searching,
                    automaticallyImplyLeading: false,
                    toolbarHeight: AppLogo.barHeight(cfg),
                    titleSpacing: 12,
                    title: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 200),
                      switchInCurve: Curves.easeOutCubic,
                      child: _searching
                          ? KeyedSubtree(
                              key: const ValueKey('search'),
                              child: _searchField(),
                            )
                          : const Row(
                              key: ValueKey('title'),
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                // شعار التطبيق (الرمز فقط) بجانب عنوان الصفحة.
                                AppLogo(
                                    size: AppLogo.barSize,
                                    showWordmark: false,
                                    useDx: false),
                                SizedBox(width: AppLogo.wordmarkGap),
                                Text('استكشف'),
                              ],
                            ),
                    ),
                    actions: [
                      if (_searching)
                        _barButton(
                          tooltip: 'إغلاق البحث',
                          icon: Icons.close_rounded,
                          size: iconSize,
                          onPressed: _closeSearch,
                        )
                      else
                        _barButton(
                          tooltip: 'بحث',
                          icon: kSearchIcons[cfg.str('searchIcon')] ??
                              Icons.search_rounded,
                          size: iconSize,
                          onPressed: _openSearch,
                        ),
                      const SizedBox(width: 8),
                    ],
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 2, bottom: 6),
                      child: _searching
                          ? ElasticTabsBar(
                              key: const ValueKey('searchFilters'),
                              index: _filter.index,
                              height: 40,
                              fontSize: 14,
                              onChanged: (i) => setState(
                                  () => _filter = _SearchFilter.values[i]),
                              labels: [
                                for (final f in _SearchFilter.values)
                                  Text(f.label)
                              ],
                            )
                          : ElasticTabsBar(
                              key: const ValueKey('exploreTabs'),
                              index: _tab.index,
                              height: 40,
                              fontSize: 14,
                              onChanged: (i) =>
                                  setState(() => _tab = _ExploreTab.values[i]),
                              labels: [
                                for (final t in _ExploreTab.values)
                                  Text(t.label)
                              ],
                            ),
                    ),
                  ),
                  if (_searching)
                    ..._searchSlivers(following)
                  else ...[
                    if (showPeople) ...[
                      if (both)
                        const SliverToBoxAdapter(
                            child: _SectionTitle('الأشخاص')),
                      ..._peopleSlivers(people, following),
                    ],
                    if (showCommunities) ...[
                      if (both)
                        const SliverToBoxAdapter(
                            child: _SectionTitle('المجتمعات')),
                      ..._communitySlivers(communities),
                    ],
                  ],
                  const SliverToBoxAdapter(child: SizedBox(height: 96)),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title, {this.onMore});

  final String title;
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) {
    final text = Text(
      title,
      style:
          context.textStyles.titleMedium?.copyWith(fontWeight: FontWeight.w900),
    );
    if (onMore == null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
        child: text,
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 12, 0),
      child: Row(
        children: [
          Expanded(child: text),
          TextButton(onPressed: onMore, child: const Text('عرض الكل')),
        ],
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
