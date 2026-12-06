import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/theme_x.dart';
import '../../../../core/widgets/open_profile.dart';
import '../../../../core/widgets/user_avatar.dart';
import '../../../../data/models/app_user.dart';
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

class LikersSheet extends ConsumerStatefulWidget {
  const LikersSheet({super.key, required this.postId});

  final String postId;

  @override
  ConsumerState<LikersSheet> createState() => _LikersSheetState();
}

class _LikersSheetState extends ConsumerState<LikersSheet> {
  List<AppUser>? _users;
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
          _users = list;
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

  @override
  Widget build(BuildContext context) {
    final users = _users;
    final h = MediaQuery.of(context).size.height;
    // يمتد لأعلى الشاشة، إلا إذا كان العدد قليلاً فيأخذ حجم المحتوى
    final wanted = users == null ? h * 0.5 : 70.0 + users.length * 72;
    final me = ref.watch(currentUserProvider);
    return SizedBox(
      height: wanted.clamp(h * 0.3, h).toDouble(),
      child: Column(
        children: [
          const Text('المعجبون',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          const SizedBox(height: 8),
          const Divider(height: 1),
          Expanded(
            child: _failed
                ? const Center(child: Text('تعذّر تحميل المعجبين'))
                : users == null
                    ? const Center(child: CircularProgressIndicator())
                    : users.isEmpty
                        ? Center(
                            child: Text('لا إعجابات بعد',
                                style: TextStyle(color: context.muted)),
                          )
                        : ListView(
                            children: [
                              for (final u in users)
                                ListTile(
                                  leading: UserAvatar(user: u, radius: 22),
                                  title: Text(u.name,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w800)),
                                  trailing: u.id == me.id
                                      ? null
                                      : _following.contains(u.id)
                                          ? OutlinedButton(
                                              style: OutlinedButton.styleFrom(
                                                  minimumSize:
                                                      const Size(88, 36)),
                                              onPressed: () =>
                                                  _toggleFollow(u),
                                              child: const Text('تتابعه'),
                                            )
                                          : FilledButton(
                                              style: FilledButton.styleFrom(
                                                  minimumSize:
                                                      const Size(88, 36)),
                                              onPressed: () =>
                                                  _toggleFollow(u),
                                              child: const Text('متابعة'),
                                            ),
                                  onTap: () {
                                    final nav = Navigator.of(context);
                                    nav.pop();
                                    openUserProfile(nav.context, u);
                                  },
                                ),
                            ],
                          ),
          ),
        ],
      ),
    );
  }
}
