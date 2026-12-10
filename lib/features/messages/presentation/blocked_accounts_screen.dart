import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/features.dart';
import '../../../core/theme/theme_x.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../data/models/app_user.dart';
import '../../../data/providers.dart';
import 'chat_widgets.dart';

class BlockedAccountsScreen extends ConsumerStatefulWidget {
  const BlockedAccountsScreen({super.key});

  @override
  ConsumerState<BlockedAccountsScreen> createState() =>
      _BlockedAccountsScreenState();
}

class _BlockedAccountsScreenState extends ConsumerState<BlockedAccountsScreen> {
  List<AppUser>? _users;
  bool _failed = false;
  final _busy = <String>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await ref.read(profileRepositoryProvider).blockedUsers();
      if (mounted) setState(() => _users = list);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _unblock(AppUser u) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy.add(u.id));
    try {
      await ref.read(profileRepositoryProvider).unblockUser(u.id);
      if (!mounted) return;
      setState(() => _users = _users?.where((e) => e.id != u.id).toList());
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('تم إلغاء حظر ${u.name}')));
    } catch (_) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('تعذّر إلغاء الحظر')));
    } finally {
      if (mounted) setState(() => _busy.remove(u.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final users = _users;
    return Scaffold(
      appBar: AppBar(title: const Text('الحسابات المحظورة')),
      body: _failed
          ? const Center(child: Text('تعذّر تحميل الحسابات المحظورة'))
          : users == null
              ? const Center(child: CircularProgressIndicator())
              : users.isEmpty
                  ? chatHint(context, 'لا توجد حسابات محظورة')
                  : ListView.builder(
                      itemCount: users.length,
                      itemBuilder: (context, i) {
                        final u = users[i];
                        return ListTile(
                          leading: UserAvatar(
                              user: u, radius: 22, openProfile: false),
                          title: Text(u.name,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w800)),
                          subtitle: !kShowHandle
                              ? null
                              : Text('@${u.handle}',
                                  textDirection: TextDirection.ltr,
                                  style: TextStyle(color: context.muted)),
                          trailing: OutlinedButton(
                            onPressed:
                                _busy.contains(u.id) ? null : () => _unblock(u),
                            child: const Text('إلغاء الحظر'),
                          ),
                        );
                      },
                    ),
    );
  }
}
