import '../../../core/config/features.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app_studio.dart';
import '../../../core/theme/theme_x.dart';
import '../../../core/utils/arabic_numbers.dart';
import '../../../core/utils/time_ago.dart';
import '../../../core/widgets/open_profile.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../data/models/app_user.dart';
import '../../../data/models/community.dart';
import '../../../data/models/keyword_hit.dart';
import '../../../data/models/post.dart';
import '../../../data/providers.dart';
import '../../home/application/feed_notifier.dart';
import '../../home/presentation/widgets/comments_sheet.dart';
import '../../../core/icons/app_icons.dart';

/// نطاقات البحث. ظهور كل نطاق يتحكم به استوديو التخصيص
/// (تبويب «الشريط العلوي»).
enum SearchScope {
  all('الكل', 'searchTabAll', Icons.apps_rounded),
  people('الأشخاص', 'searchTabPeople', Icons.people_alt_outlined),
  communities('المجتمعات', 'searchTabCommunities', Icons.groups_2_outlined),
  posts('المنشورات', 'searchTabPosts', Icons.article_outlined),
  keywords('الكلمات المفتاحية', 'searchTabKeywords', Icons.tag_rounded);

  const SearchScope(this.label, this.cfgKey, this.icon);
  final String label;
  final String cfgKey;
  final IconData icon;
}

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  static const _previewCount = 3;

  final _ctrl = TextEditingController();
  Timer? _debounce;
  int _token = 0;

  SearchScope _scope = SearchScope.all;
  String _query = '';
  bool _loading = false;
  bool _failed = false;

  List<AppUser> _people = const [];
  List<Community> _communities = const [];
  List<Post> _posts = const [];
  List<KeywordHit> _keywords = const [];

  @override
  void dispose() {
    _debounce?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  void _onChanged(String text) {
    _debounce?.cancel();
    final q = text.trim();
    if (q.isEmpty) {
      _token++;
      setState(() {
        _query = '';
        _loading = false;
        _failed = false;
        _people = const [];
        _communities = const [];
        _posts = const [];
        _keywords = const [];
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
      _loading = true;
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

    // تُطلق الاستعلامات الأربعة معاً ثم تُنتظر نتائجها
    final fPeople = safe(repo.people(q));
    final fCommunities = safe(repo.communities(q));
    final fPosts = safe(repo.posts(q));
    final fKeywords = safe(repo.keywords(q));
    final people = await fPeople;
    final communities = await fCommunities;
    final posts = await fPosts;
    final keywords = await fKeywords;

    if (!mounted || token != _token) return;
    setState(() {
      _people = people;
      _communities = communities;
      _posts = posts;
      _keywords = keywords;
      _failed = failures == 4;
      _loading = false;
    });
  }

  void _pickKeyword(KeywordHit k) {
    _ctrl.text = k.keyword;
    _ctrl.selection = TextSelection.collapsed(offset: _ctrl.text.length);
    setState(() => _scope = SearchScope.posts);
    _search();
  }

  void _showCommunity(Community c) {
    showModalBottomSheet<void>(
      useRootNavigator: true,
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _CommunityIcon(radius: 28),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(c.name,
                        style: Theme.of(ctx)
                            .textTheme
                            .titleLarge
                            ?.copyWith(fontWeight: FontWeight.w800)),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text('${toArabicDigits(c.members)} عضو',
                  style: TextStyle(color: ctx.muted)),
              if (c.description.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(c.description),
              ],
            ],
          ),
        ),
      ),
    );
  }

  List<SearchScope> _visibleScopes(AppCfg cfg) {
    final list = [
      for (final s in SearchScope.values)
        if (cfg.flag(s.cfgKey)) s,
    ];
    return list.isEmpty ? [SearchScope.all] : list;
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppCfg>(
      valueListenable: AppStudio.config,
      builder: (context, cfg, _) {
        final scopes = _visibleScopes(cfg);
        final scope = scopes.contains(_scope) ? _scope : scopes.first;
        return Scaffold(
          appBar: AppBar(title: const Text('بحث')),
          body: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                child: TextField(
                  controller: _ctrl,
                  autofocus: true,
                  textInputAction: TextInputAction.search,
                  onChanged: _onChanged,
                  onSubmitted: (_) => _search(),
                  decoration: InputDecoration(
                    hintText: 'ابحث عن أشخاص، مجتمعات، منشورات...',
                    prefixIcon: const AppIcon(Icons.search_rounded),
                    suffixIcon: _ctrl.text.isEmpty
                        ? null
                        : IconButton(
                            icon: const AppIcon(Icons.close_rounded),
                            onPressed: () {
                              _ctrl.clear();
                              _onChanged('');
                            },
                          ),
                  ),
                ),
              ),
              if (scopes.length > 1)
                SizedBox(
                  height: 56,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    itemCount: scopes.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (_, i) => ChoiceChip(
                      label: Text(scopes[i].label),
                      selected: scopes[i] == scope,
                      showCheckmark: false,
                      shape: const StadiumBorder(),
                      onSelected: (_) => setState(() => _scope = scopes[i]),
                    ),
                  ),
                )
              else
                const SizedBox(height: 8),
              Expanded(child: _body(context, scope, scopes)),
            ],
          ),
        );
      },
    );
  }

  Widget _message(BuildContext context, IconData icon, String text,
      {VoidCallback? retry}) {
    return ListView(
      children: [
        const SizedBox(height: 90),
        Center(child: AppIcon(icon, size: 48, color: context.muted)),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Text(text,
              textAlign: TextAlign.center,
              style: TextStyle(color: context.muted)),
        ),
        if (retry != null)
          Center(
            child: TextButton(
              onPressed: retry,
              child: const Text('إعادة المحاولة'),
            ),
          ),
      ],
    );
  }

  Widget _body(BuildContext context, SearchScope scope, List<SearchScope> scopes) {
    if (_query.isEmpty) {
      return _message(context, Icons.search_rounded,
          'اكتب كلمة للبحث في الأشخاص والمجتمعات والمنشورات والكلمات المفتاحية');
    }
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_failed) {
      return _message(context, Icons.wifi_off_rounded, 'تعذّر تنفيذ البحث',
          retry: _search);
    }

    if (scope == SearchScope.all) {
      final sections = <Widget>[];
      void section(SearchScope s, int total, List<Widget> Function() rows) {
        if (!scopes.contains(s) || total == 0) return;
        sections.add(_SectionHeader(
          title: s.label,
          onMore: total > _previewCount && scopes.contains(s)
              ? () => setState(() => _scope = s)
              : null,
        ));
        sections.addAll(rows());
      }

      section(SearchScope.people, _people.length,
          () => [for (final u in _people.take(_previewCount)) _tilePerson(u)]);
      section(
          SearchScope.communities,
          _communities.length,
          () => [
                for (final c in _communities.take(_previewCount))
                  _tileCommunity(c)
              ]);
      section(SearchScope.posts, _posts.length,
          () => [for (final p in _posts.take(_previewCount)) _tilePost(p)]);
      section(
          SearchScope.keywords,
          _keywords.length,
          () => [
                for (final k in _keywords.take(_previewCount)) _tileKeyword(k)
              ]);

      if (sections.isEmpty) return _noResults(context);
      return ListView(children: [...sections, const SizedBox(height: 24)]);
    }

    final List<Widget> rows = switch (scope) {
      SearchScope.people => [for (final u in _people) _tilePerson(u)],
      SearchScope.communities => [
          for (final c in _communities) _tileCommunity(c)
        ],
      SearchScope.posts => [for (final p in _posts) _tilePost(p)],
      SearchScope.keywords => [for (final k in _keywords) _tileKeyword(k)],
      SearchScope.all => const [],
    };
    if (rows.isEmpty) return _noResults(context);
    return ListView(children: [...rows, const SizedBox(height: 24)]);
  }

  Widget _noResults(BuildContext context) => _message(
      context, Icons.search_off_rounded, 'لا توجد نتائج لـ «$_query»');

  Widget _tilePerson(AppUser u) => _PersonTile(user: u, query: _query);

  Widget _tileCommunity(Community c) => ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 20),
        leading: _CommunityIcon(radius: 24),
        title: Text.rich(
          _highlight(c.name, _query,
              const TextStyle(fontWeight: FontWeight.w800), context),
        ),
        subtitle: Text(
          c.description.isEmpty
              ? '${toArabicDigits(c.members)} عضو'
              : '${toArabicDigits(c.members)} عضو • ${c.description}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        onTap: () => _showCommunity(c),
      );

  Widget _tilePost(Post p) => InkWell(
        onTap: () => showCommentsSheet(context, p),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              UserAvatar(user: p.author, radius: 20, openProfile: true),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(p.author.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w800)),
                        ),
                        Text('  •  ${timeAgoAr(p.createdAt)}',
                            style: TextStyle(color: context.muted, fontSize: 12)),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text.rich(
                      _highlight(p.text, _query, const TextStyle(), context),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        AppIcon(Icons.favorite_border_rounded,
                            size: 16, color: context.muted),
                        const SizedBox(width: 4),
                        Text(compactCount(p.likes),
                            style:
                                TextStyle(color: context.muted, fontSize: 12)),
                        const SizedBox(width: 14),
                        AppIcon(Icons.mode_comment_outlined,
                            size: 16, color: context.muted),
                        const SizedBox(width: 4),
                        Text(compactCount(p.comments),
                            style:
                                TextStyle(color: context.muted, fontSize: 12)),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );

  Widget _tileKeyword(KeywordHit k) => ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 20),
        leading: CircleAvatar(
          backgroundColor: context.colors.primary.withAlpha(28),
          child: AppIcon(k.isTag ? Icons.tag_rounded : Icons.notes_rounded,
              color: context.colors.primary),
        ),
        title: Text.rich(
          _highlight(k.keyword, _query,
              const TextStyle(fontWeight: FontWeight.w800), context),
        ),
        subtitle: Text('${compactCount(k.count)} منشور'),
        trailing: AppIcon(Icons.chevron_left_rounded, color: context.muted),
        onTap: () => _pickKeyword(k),
      );
}

/// يلوّن موضع الكلمة المبحوث عنها داخل النص.
TextSpan _highlight(String text, String query, TextStyle base, BuildContext ctx) {
  final q = query.replaceAll('#', '').replaceAll('@', '').trim();
  if (q.isEmpty) return TextSpan(text: text, style: base);
  final lowText = text.toLowerCase();
  final lowQ = q.toLowerCase();
  final mark = base.copyWith(
    color: ctx.colors.primary,
    fontWeight: FontWeight.w900,
  );
  final spans = <TextSpan>[];
  var i = 0;
  while (true) {
    final j = lowText.indexOf(lowQ, i);
    if (j < 0) break;
    if (j > i) spans.add(TextSpan(text: text.substring(i, j)));
    spans.add(TextSpan(text: text.substring(j, j + q.length), style: mark));
    i = j + q.length;
  }
  if (i < text.length) spans.add(TextSpan(text: text.substring(i)));
  return TextSpan(style: base, children: spans);
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, this.onMore});

  final String title;
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 12, 2),
        child: Row(
          children: [
            Expanded(
              child: Text(title,
                  style: context.textStyles.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w900)),
            ),
            if (onMore != null)
              TextButton(onPressed: onMore, child: const Text('عرض الكل')),
          ],
        ),
      );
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

class _PersonTile extends ConsumerStatefulWidget {
  const _PersonTile({required this.user, required this.query});

  final AppUser user;
  final String query;

  @override
  ConsumerState<_PersonTile> createState() => _PersonTileState();
}

class _PersonTileState extends ConsumerState<_PersonTile> {
  bool _busy = false;

  Future<void> _toggle(bool follow) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await ref.read(socialRepositoryProvider).setFollow(widget.user.id, follow);
    } catch (_) {}
    ref.invalidate(followingIdsProvider);
    ref.invalidate(storiesProvider);
    ref.invalidate(feedProvider);
    try {
      await ref.read(followingIdsProvider.future);
    } catch (_) {}
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final u = widget.user;
    final followed = (ref.watch(followingIdsProvider).valueOrNull ??
            const <String>{})
        .contains(u.id);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      leading: UserAvatar(user: u, openProfile: true),
      onTap: () => openUserProfile(context, u),
      title: Text.rich(_highlight(u.name, widget.query,
          const TextStyle(fontWeight: FontWeight.w800), context)),
      subtitle: !kShowHandle ? null : Text('@${u.handle}', textDirection: TextDirection.ltr),
      trailing: followed
          ? OutlinedButton(
              style:
                  OutlinedButton.styleFrom(minimumSize: const Size(92, 38)),
              onPressed: _busy ? null : () => _toggle(false),
              child: const Text('تتابعه'),
            )
          : FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size(92, 38),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: _busy ? null : () => _toggle(true),
              child: const Text('تابِع'),
            ),
    );
  }
}
