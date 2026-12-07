import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/reactions.dart';
import '../../../../core/theme/theme_x.dart';
import '../../../../core/utils/arabic_numbers.dart';
import '../../../../core/widgets/open_profile.dart';
import '../../../../core/widgets/user_avatar.dart';
import '../../../../data/models/app_user.dart';
import '../../../../data/models/post.dart';
import '../../../../data/providers.dart';

Future<void> showLikersSheet(BuildContext context, String postId) {
  return showModalBottomSheet<void>(
    useRootNavigator: true,
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => LikersSheet(postId: postId),
  );
}

/// المتفاعلون: تبويب «الكل» ثم تبويب لكل تفاعل، من الأكثر إلى الأقل.
class LikersSheet extends ConsumerStatefulWidget {
  const LikersSheet({super.key, required this.postId});

  final String postId;

  @override
  ConsumerState<LikersSheet> createState() => _LikersSheetState();
}

class _LikersSheetState extends ConsumerState<LikersSheet> {
  List<PostLiker>? _likers;
  bool _failed = false;
  final Set<String> _following = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list =
          await ref.read(profileRepositoryProvider).likers(widget.postId);
      Set<String> ids = {};
      try {
        ids = await ref.read(socialRepositoryProvider).followingIds();
      } catch (_) {}
      if (mounted) {
        setState(() {
          _likers = list;
          _following
            ..clear()
            ..addAll(ids);
        });
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _toggleFollow(AppUser u) async {
    final on = !_following.contains(u.id);
    setState(() => on ? _following.add(u.id) : _following.remove(u.id));
    try {
      await ref.read(socialRepositoryProvider).setFollow(u.id, on);
      ref.invalidate(followingIdsProvider);
    } catch (_) {
      if (!mounted) return;
      setState(() => on ? _following.remove(u.id) : _following.add(u.id));
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('تعذّرت العملية')));
    }
  }

  Widget _row(PostLiker l, String myId) {
    final u = l.user;
    final r = reactionOf(l.reaction) ?? kReactions.first;
    return ListTile(
      leading: SizedBox(
        width: 48,
        height: 48,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Center(child: UserAvatar(user: u, radius: 22)),
            PositionedDirectional(
              end: -4,
              bottom: -4,
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  color: context.colors.surface,
                  shape: BoxShape.circle,
                ),
                child: ReactionIcon(r, size: 14),
              ),
            ),
          ],
        ),
      ),
      title: Text(u.name, style: const TextStyle(fontWeight: FontWeight.w800)),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Row(
          children: [
            LevelBar(
              fill: l.level.clamp(1, 3).toDouble(),
              color: r.color,
              segWidth: 22,
              height: 4,
            ),
            const SizedBox(width: 8),
            Text(
              kLevelNames[l.level.clamp(1, 3).toInt() - 1],
              style: TextStyle(
                color: r.color,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
      trailing: u.id == myId
          ? null
          : _following.contains(u.id)
              ? OutlinedButton(
                  style: OutlinedButton.styleFrom(
                      minimumSize: const Size(88, 36)),
                  onPressed: () => _toggleFollow(u),
                  child: const Text('تتابعه'),
                )
              : FilledButton(
                  style:
                      FilledButton.styleFrom(minimumSize: const Size(88, 36)),
                  onPressed: () => _toggleFollow(u),
                  child: const Text('متابعة'),
                ),
      onTap: () {
        final nav = Navigator.of(context);
        nav.pop();
        openUserProfile(nav.context, u);
      },
    );
  }

  Widget _tab(Widget icon, int n) => Tab(
        height: 40,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            icon,
            const SizedBox(width: 5),
            Text(toArabicDigits(n),
                style: const TextStyle(fontWeight: FontWeight.w700)),
          ],
        ),
      );

  Widget _body(List<PostLiker> all, String myId) {
    if (all.isEmpty) {
      return Center(
        child: Text('لا تفاعلات بعد', style: TextStyle(color: context.muted)),
      );
    }
    final counts = <String, int>{};
    for (final l in all) {
      counts[l.reaction] = (counts[l.reaction] ?? 0) + 1;
    }
    final order = counts.keys.where((k) => reactionOf(k) != null).toList()
      ..sort((a, b) => counts[b]!.compareTo(counts[a]!));

    Widget list(List<PostLiker> items) => ListView(
          children: [for (final l in items) _row(l, myId)],
        );

    return DefaultTabController(
      length: order.length + 1,
      child: Column(
        children: [
          TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            dividerColor: context.hairline,
            tabs: [
              Tab(
                height: 40,
                child: Text('الكل ${toArabicDigits(all.length)}',
                    style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
              for (final k in order)
                _tab(ReactionIcon(reactionOf(k)!, size: 16), counts[k]!),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                list(all),
                for (final k in order)
                  list([for (final l in all) if (l.reaction == k) l]),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final likers = _likers;
    final h = MediaQuery.of(context).size.height;
    final wanted = likers == null ? h * 0.5 : 120.0 + likers.length * 72;
    final me = ref.watch(currentUserProvider);
    return SizedBox(
      height: wanted.clamp(h * 0.4, h).toDouble(),
      child: _failed
          ? const Center(child: Text('تعذّر تحميل المتفاعلين'))
          : likers == null
              ? const Center(child: CircularProgressIndicator())
              : _body(likers, me.id),
    );
  }
}
