import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/theme_x.dart';
import '../../../../core/widgets/open_profile.dart';
import '../../../../core/widgets/user_avatar.dart';
import '../../../../data/models/app_user.dart';
import '../../../../data/providers.dart';

Future<void> showLikersSheet(BuildContext context, String postId) {
  return showModalBottomSheet<void>(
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

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list =
          await ref.read(profileRepositoryProvider).likers(widget.postId);
      if (mounted) setState(() => _users = list);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final users = _users;
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.6,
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
                                  subtitle: Text('@${u.handle}',
                                      textDirection: TextDirection.ltr,
                                      textAlign: TextAlign.start),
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
