import '../../../core/config/features.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/theme_x.dart';
import '../../../core/widgets/open_profile.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../data/models/app_user.dart';
import '../../../data/providers.dart';

final incomingRequestsProvider = FutureProvider.autoDispose<List<AppUser>>(
  (ref) => ref.watch(profileRepositoryProvider).incomingRequests(),
);

class FriendRequestsScreen extends StatelessWidget {
  const FriendRequestsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('طلبات الصداقة')),
      body: const FriendRequestsList(),
    );
  }
}

/// قائمة طلبات الصداقة الواردة (قبول / رفض). تُستخدم في شاشة الطلبات
/// وفي شاشة «طلبات الصداقة» المستقلة.
class FriendRequestsList extends ConsumerWidget {
  const FriendRequestsList({super.key});

  Future<void> _respond(
      BuildContext context, WidgetRef ref, AppUser u, bool accept) async {
    try {
      await ref.read(profileRepositoryProvider).friendRespond(u.id, accept);
      ref.invalidate(incomingRequestsProvider);
      ref.invalidate(myProfileProvider);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذّر تنفيذ العملية')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(incomingRequestsProvider);
    return async.when(
 skipLoadingOnReload: true,
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, __) => Center(
        child: TextButton(
          onPressed: () => ref.invalidate(incomingRequestsProvider),
          child: const Text('تعذّر التحميل، إعادة المحاولة'),
        ),
      ),
      data: (list) => RefreshIndicator(
        onRefresh: () => ref.refresh(incomingRequestsProvider.future),
        child: list.isEmpty
            ? ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  const SizedBox(height: 140),
                  Center(
                    child: Text('لا توجد طلبات صداقة',
                        style: TextStyle(color: context.muted)),
                  ),
                ],
              )
            : ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  for (final u in list)
                    ListTile(
                      leading: UserAvatar(user: u, radius: 24, openProfile: true),
                      title: Text(u.name,
                          style: const TextStyle(fontWeight: FontWeight.w800)),
                      subtitle: !kShowHandle ? null : Text('@${u.handle}',
                          textDirection: TextDirection.ltr,
                          textAlign: TextAlign.start),
                      onTap: () => openUserProfile(context, u),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          FilledButton(
                            style: FilledButton.styleFrom(
                                minimumSize: const Size(70, 38)),
                            onPressed: () => _respond(context, ref, u, true),
                            child: const Text('قبول'),
                          ),
                          const SizedBox(width: 6),
                          OutlinedButton(
                            style: OutlinedButton.styleFrom(
                                minimumSize: const Size(60, 38)),
                            onPressed: () => _respond(context, ref, u, false),
                            child: const Text('رفض'),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}
