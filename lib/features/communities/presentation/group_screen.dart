import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/theme_x.dart';
import '../../../core/utils/arabic_numbers.dart';
import '../../../core/utils/time_ago.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../data/models/app_user.dart';
import '../../../data/models/community.dart';
import '../../../data/models/community_group.dart';
import '../../../data/models/group_post.dart';
import '../../../data/providers.dart';
import 'group_composer_sheet.dart';
import 'group_thread_screen.dart';

void _toast(BuildContext context, String msg) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(msg)));

/// صفحة المجموعة: معاينتها، الانضمام إليها، ومنشوراتها.
class GroupScreen extends ConsumerWidget {
  const GroupScreen(
      {super.key, required this.community, required this.groupId});

  final Community community;
  final String groupId;

  void _refresh(WidgetRef ref) {
    ref.invalidate(communityGroupsProvider(community.id));
    ref.invalidate(communityMemberProvider(community.id));
    ref.invalidate(groupPostsProvider(groupId));
  }

  Future<void> _run(
      BuildContext context, WidgetRef ref, Future<void> Function() job) async {
    try {
      await job();
    } catch (_) {
      if (context.mounted) _toast(context, 'تعذّرت العملية');
    }
    _refresh(ref);
  }

  Future<void> _compose(BuildContext context, WidgetRef ref) async {
    final published = await showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => GroupComposerSheet(groupId: groupId),
    );
    if (published == true) ref.invalidate(groupPostsProvider(groupId));
  }

  Widget _message(BuildContext context, String text) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
        child: Text(text,
            textAlign: TextAlign.center,
            style: TextStyle(color: context.muted)),
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final groups = ref.watch(communityGroupsProvider(community.id));
    final list = groups.valueOrNull;
    CommunityGroup? group;
    for (final g in list ?? const <CommunityGroup>[]) {
      if (g.id == groupId) group = g;
    }
    if (group == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(
          child: groups.isLoading
              ? const CircularProgressIndicator()
              : _message(context, 'تعذّر فتح المجموعة'),
        ),
      );
    }
    final g = group;
    final repo = ref.read(communityRepositoryProvider);
    final communityMember =
        ref.watch(communityMemberProvider(community.id)).valueOrNull ?? false;
    final member = g.status == GroupStatus.member;
    final canRead = member || g.privacy == GroupPrivacy.public;

    return Scaffold(
      appBar: AppBar(title: Text(g.name)),
      floatingActionButton: member
          ? FloatingActionButton.extended(
              onPressed: () => _compose(context, ref),
              icon: const Icon(Icons.edit_rounded),
              label: const Text('منشور جديد'),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: () async => _refresh(ref),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
          children: [
            Text(
              '${community.name} • ${g.privacy.label} • ${toArabicDigits(g.members)} عضو',
              style: TextStyle(color: context.muted),
            ),
            if (g.description.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(g.description),
            ],
            if (!member) ...[
              const SizedBox(height: 12),
              if (!communityMember)
                FilledButton(
                  onPressed: () => _run(context, ref,
                      () => repo.setMembership(community.id, true)),
                  child: const Text('انضم إلى المجتمع أولًا'),
                )
              else if (g.status == GroupStatus.pending)
                OutlinedButton(
                  onPressed: () =>
                      _run(context, ref, () => repo.leaveGroup(g.id)),
                  child: const Text('إلغاء طلب الانضمام'),
                )
              else
                FilledButton(
                  onPressed: () =>
                      _run(context, ref, () => repo.joinGroup(g.id)),
                  child: Text(g.privacy == GroupPrivacy.public
                      ? 'انضمام للمشاركة'
                      : 'طلب انضمام'),
                ),
            ],
            const Divider(height: 28),
            if (!canRead)
              _message(context, 'هذه مجموعة خاصة، منشوراتها تظهر للأعضاء فقط')
            else
              ref.watch(groupPostsProvider(g.id)).when(
 skipLoadingOnReload: true,
                    loading: () => const Padding(
                      padding: EdgeInsets.all(32),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                    error: (_, __) =>
                        _message(context, 'تعذّر تحميل المنشورات، اسحب للتحديث'),
                    data: (posts) => posts.isEmpty
                        ? _message(
                            context,
                            member
                                ? 'لا منشورات بعد، ابدأ أنت'
                                : 'لا منشورات بعد')
                        : Column(children: [
                            for (final p in posts)
                              GroupPostCard(
                                key: ValueKey(p.id),
                                post: p,
                                groupId: g.id,
                                member: member,
                                canDelete: g.isOwner ||
                                    p.author.id ==
                                        ref.read(currentUserProvider).id,
                              ),
                          ]),
                  ),
          ],
        ),
      ),
    );
  }
}

/// سطر صاحب المنشور أو الرد.
class GroupAuthorLine extends StatelessWidget {
  const GroupAuthorLine(
      {super.key, required this.user, required this.time, this.trailing});

  final AppUser user;
  final DateTime time;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Row(children: [
        UserAvatar(user: user, radius: 18, openProfile: true),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(user.name,
                  style: const TextStyle(fontWeight: FontWeight.w800)),
              Text(timeAgoAr(time),
                  style: TextStyle(color: context.muted, fontSize: 12)),
            ],
          ),
        ),
        if (trailing != null) trailing!,
      ]);
}

class GroupPostCard extends ConsumerWidget {
  const GroupPostCard({
    super.key,
    required this.post,
    required this.groupId,
    required this.member,
    this.canDelete = false,
    this.inThread = false,
  });

  final GroupPost post;
  final String groupId;
  final bool member;
  final bool canDelete;

  /// داخل شاشة الردود: لا يُعاد فتحها.
  final bool inThread;

  Future<void> _run(
      BuildContext context, WidgetRef ref, Future<void> Function() job) async {
    try {
      await job();
    } catch (_) {
      if (context.mounted) _toast(context, 'تعذّرت العملية');
    }
    ref.invalidate(groupPostsProvider(groupId));
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف المنشور'),
        content: const Text('لا يمكن التراجع بعد الحذف.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('حذف')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    await _run(context, ref,
        () => ref.read(communityRepositoryProvider).deleteGroupPost(post.id));
  }

  void _open(BuildContext context) =>
      Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => GroupThreadScreen(
              groupId: groupId, post: post, member: member)));

  Widget _option(BuildContext context, WidgetRef ref, int i) {
    final total = post.totalVotes;
    final share = total == 0 ? 0.0 : post.votes[i] / total;
    final mine = post.myVote == i;
    // النتائج تظهر بعد التصويت، أو لمن يعاين دون عضوية.
    final show = post.myVote != null || !member;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(dsM),
        onTap: member
            ? () => _run(context, ref,
                () => ref.read(communityRepositoryProvider).votePoll(post.id, i))
            : null,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(dsM),
          child: Stack(children: [
            if (show)
              Positioned.fill(
                child: FractionallySizedBox(
                  alignment: AlignmentDirectional.centerStart,
                  widthFactor: share,
                  child: ColoredBox(
                      color: context.colors.primary.withAlpha(mine ? 60 : 28)),
                ),
              ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(dsM),
                border: Border.all(
                    color: mine ? context.colors.primary : context.hairline),
              ),
              child: Row(children: [
                Expanded(child: Text(post.options[i])),
                if (show)
                  Text('${toArabicDigits((share * 100).round())}٪',
                      style: const TextStyle(fontWeight: FontWeight.w800)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final discussion = post.kind == GroupPostKind.discussion;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 0,
      color: context.colors.primary.withAlpha(10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: inThread ? null : () => _open(context),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              GroupAuthorLine(
                user: post.author,
                time: post.createdAt,
                trailing: canDelete
                    ? IconButton(
                        tooltip: 'حذف',
                        onPressed: () => _delete(context, ref),
                        icon: const Icon(Icons.delete_outline_rounded),
                      )
                    : null,
              ),
              if (post.kind != GroupPostKind.post) ...[
                const SizedBox(height: 10),
                Row(children: [
                  Icon(
                      discussion
                          ? Icons.forum_outlined
                          : Icons.poll_outlined,
                      size: 16,
                      color: context.colors.primary),
                  const SizedBox(width: 6),
                  Text(post.kind.label,
                      style: TextStyle(
                          color: context.colors.primary, fontSize: 12.5)),
                ]),
              ],
              if (post.title.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(post.title,
                    style: context.textStyles.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w800)),
              ],
              if (post.body.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(post.body,
                    maxLines: inThread ? null : 6,
                    overflow: inThread ? null : TextOverflow.ellipsis),
              ],
              for (var i = 0; i < post.options.length; i++)
                _option(context, ref, i),
              if (post.kind == GroupPostKind.poll)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text('عدد الأصوات: ${toArabicDigits(post.totalVotes)}',
                      style: TextStyle(color: context.muted, fontSize: 12.5)),
                ),
              if (!inThread) ...[
                const SizedBox(height: 10),
                Text(
                  discussion
                      ? 'دخول النقاش (${toArabicDigits(post.replies)})'
                      : 'الردود (${toArabicDigits(post.replies)})',
                  style: TextStyle(
                      color: context.colors.primary,
                      fontWeight: FontWeight.w800),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
