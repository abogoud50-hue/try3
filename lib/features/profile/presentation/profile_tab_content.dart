import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/icons/app_icons.dart';
import '../../../core/theme/theme_x.dart';
import '../../../core/utils/arabic_numbers.dart';
import '../../../core/widgets/motion.dart';
import '../../../data/models/community.dart';
import '../../../data/models/post.dart';
import '../../../data/providers.dart';
import '../../home/presentation/widgets/post_card.dart';
import 'profile_hobbies.dart';
import 'profile_widgets.dart';

/// المجتمعات التي انضم إليها المستخدم.
final userCommunitiesProvider = FutureProvider.autoDispose
    .family<List<Community>, String>((ref, userId) =>
        ref.watch(profileRepositoryProvider).communitiesOf(userId));

/// محتوى تبويب الملف الشخصي (مشترك بين ملفي وملف الآخرين).
class ProfileTabContent extends ConsumerWidget {
  const ProfileTabContent({
    super.key,
    required this.tab,
    required this.userId,
    required this.posts,
    required this.emptyPosts,
    required this.onReact,
    this.postsFailed = false,
    this.onRetryPosts,
    required this.onOpenTab,
  });

  /// فتح تبويب بعينه من «عرض المزيد».
  final ValueChanged<ProfileTab> onOpenTab;

  final ProfileTab tab;
  final String userId;

  /// null = ما زالت تُحمَّل.
  final List<Post>? posts;
  final bool postsFailed;
  final VoidCallback? onRetryPosts;
  final String emptyPosts;
  final void Function(Post post, String? reaction, int level) onReact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final own = ref.watch(currentUserProvider).id == userId;
    if (tab == ProfileTab.hobbies) {
      final async = ref.watch(userHobbiesProvider(userId));
      if (!async.hasValue) return const PostSkeletonList(count: 1);
      final items = async.requireValue;
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Column(children: [
          if (items.isEmpty)
            const ProfileEmpty('لا توجد هوايات بعد')
          else
            HobbyChips(items),
          if (own) _editHobbies(context, ref, items.isEmpty),
        ]),
      );
    }

    var communities = const <Community>[];
    if (tab == ProfileTab.all || tab == ProfileTab.communities) {
      final async = ref.watch(userCommunitiesProvider(userId));
      communities = async.valueOrNull ?? const [];
      if (tab == ProfileTab.communities) {
        if (async.hasError) {
          return _retry('تعذّر تحميل المجتمعات',
              () => ref.invalidate(userCommunitiesProvider(userId)));
        }
        if (async.isLoading && !async.hasValue) {
          return const PostSkeletonList(count: 2);
        }
        if (communities.isEmpty) {
          return const ProfileEmpty('لا توجد مجتمعات بعد');
        }
        return Column(children: _tiles(context, communities));
      }
    }

    final list = posts;
    if (list == null) {
      final state = postsFailed
          ? _retry('تعذّر تحميل المنشورات', onRetryPosts)
          : const PostSkeletonList(count: 2);
      if (tab != ProfileTab.all) return state;
      return Column(children: [
        ..._info(context, ref, own, communities),
        _title(context, 'المنشورات'),
        state,
      ]);
    }

    if (tab == ProfileTab.images) {
      final urls = [
        for (final p in list)
          if (p.imageUrl != null) p.imageUrl!
      ];
      if (urls.isEmpty) return const ProfileEmpty('لا توجد صور بعد');
      return ProfileImagesGrid(urls: urls);
    }

    return Column(children: [
      if (tab == ProfileTab.all) ...[
        ..._info(context, ref, own, communities),
        _title(context, 'المنشورات'),
      ],
      if (list.isEmpty) ProfileEmpty(emptyPosts),
      for (var i = 0; i < list.length; i++)
        PostEntrance(
          key: ValueKey(list[i].id),
          id: list[i].id,
          index: i,
          child: PostCard(
            post: list[i],
            onReact: (r, l) => onReact(list[i], r, l),
          ),
        ),
    ]);
  }

  /// «المعلومات العامة» في تبويب الكل: خمس هوايات ثم أبرز ثلاثة مجتمعات.
  List<Widget> _info(BuildContext context, WidgetRef ref, bool own,
      List<Community> communities) {
    final hobbies =
        ref.watch(userHobbiesProvider(userId)).valueOrNull ?? const <String>[];
    final top = [...communities]
      ..sort((a, b) => b.members.compareTo(a.members));
    final tabs = profileTabs();
    Widget more(ProfileTab t) => TextButton(
        onPressed: () => onOpenTab(t), child: const Text('عرض المزيد'));
    return [
      _title(context, 'المعلومات العامة'),
      ...[
        _label(context, 'الهوايات'),
        if (hobbies.isEmpty && !own) _none(context, 'لا توجد هوايات بعد'),
        if (hobbies.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: HobbyChips(hobbies.take(5).toList()),
            ),
          ),
        if (hobbies.length > 5 && tabs.contains(ProfileTab.hobbies))
          more(ProfileTab.hobbies),
        if (own) _editHobbies(context, ref, hobbies.isEmpty),
      ],
      ...[
        const SizedBox(height: 14),
        _label(
            context,
            communities.isEmpty
                ? 'المجتمعات'
                : 'عضو في ${toArabicDigits(communities.length)} من المجتمعات'),
        if (communities.isEmpty) _none(context, 'لا توجد مجتمعات بعد'),
        ..._tiles(context, top.take(3).toList()),
        if (communities.length > 3 && tabs.contains(ProfileTab.communities))
          more(ProfileTab.communities),
      ],
      const SizedBox(height: 22),
    ];
  }

  Widget _editHobbies(BuildContext context, WidgetRef ref, bool empty) =>
      TextButton(
        onPressed: () => editHobbies(context, ref, userId),
        child: Text(empty ? 'إضافة هوايات' : 'تعديل الهوايات'),
      );

  Widget _title(BuildContext context, String text) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 12),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: Text(text,
              style: context.textStyles.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800)),
        ),
      );

  Widget _label(BuildContext context, String text) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: Text(text,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
        ),
      );

  Widget _none(BuildContext context, String text) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: Text(text, style: TextStyle(color: context.muted)),
        ),
      );

  List<Widget> _tiles(BuildContext context, List<Community> items) => [
        for (final c in items)
          ListTile(
            leading: CircleAvatar(
              backgroundColor: context.colors.primary.withAlpha(30),
              child: AppIcon(Icons.groups_2_outlined,
                  color: context.colors.primary),
            ),
            title: Text(c.name,
                style: const TextStyle(fontWeight: FontWeight.w800)),
            subtitle: Text(
              '${toArabicDigits(c.members)} عضو'
              '${c.description.isEmpty ? '' : ' · ${c.description}'}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ];

  Widget _retry(String text, VoidCallback? onRetry) => Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          children: [
            Text(text),
            const SizedBox(height: 8),
            TextButton(
                onPressed: onRetry, child: const Text('إعادة المحاولة')),
          ],
        ),
      );
}
