import '../../../core/config/features.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/theme_x.dart';
import '../../../core/utils/arabic_numbers.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../data/models/conversation.dart';
import '../../../data/providers.dart';
import '../../../core/icons/app_icons.dart';
import '../../../core/widgets/motion.dart';

class MessagesScreen extends ConsumerWidget {
  const MessagesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final conversations = ref.watch(conversationsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('الرسائل'),
        actions: [
          IconButton(
            onPressed: () => _newChat(context),
            icon: const AppIcon(Icons.edit_square),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: conversations.when(
        loading: () => const SkeletonList(),
        error: (e, _) => const Center(child: Text('تعذّر تحميل المحادثات')),
        data: (items) => ListView.separated(
          padding: const EdgeInsets.only(bottom: 24),
          itemCount: items.length,
          separatorBuilder: (context, i) =>
              const Divider(indent: 84, endIndent: 20),
          itemBuilder: (context, i) => _ConversationTile(items[i]),
        ),
      ),
    );
  }
}

class _ConversationTile extends StatelessWidget {
  const _ConversationTile(this.conversation);

  final Conversation conversation;

  @override
  Widget build(BuildContext context) {
    final hasUnread = conversation.unread > 0;

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
      leading: UserAvatar(user: conversation.user, radius: 26, openProfile: true),
      title: Text(
        conversation.user.name,
        style: const TextStyle(fontWeight: FontWeight.w800),
      ),
      subtitle: Text(
        conversation.lastMessage,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: hasUnread ? context.colors.onSurface : context.muted,
          fontWeight: hasUnread ? FontWeight.w700 : FontWeight.w400,
        ),
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            conversation.time,
            style: context.textStyles.labelSmall?.copyWith(color: context.muted),
          ),
          const SizedBox(height: 6),
          if (hasUnread)
            Container(
              constraints: const BoxConstraints(minWidth: 22),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                gradient: AppColors.brand,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                toArabicDigits(conversation.unread),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                ),
              ),
            )
          else
            const SizedBox(height: 20),
        ],
      ),
      onTap: () => context.push(AppRoutes.chat, extra: conversation.user),
    );
  }
}

void _newChat(BuildContext context) {
  showModalBottomSheet<void>(
      useRootNavigator: true,
    context: context,
    showDragHandle: true,
    builder: (sheetCtx) => Consumer(
      builder: (c, ref, _) {
        final users = ref.watch(suggestedUsersProvider);
        return users.when(
          loading: () => const SizedBox(
            height: 160,
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (e, _) => const SizedBox(
            height: 160,
            child: Center(child: Text('تعذّر تحميل المستخدمين')),
          ),
          data: (list) => list.isEmpty
              ? const SizedBox(
                  height: 160,
                  child: Center(child: Text('لا يوجد مستخدمون بعد')),
                )
              : ListView(
                  shrinkWrap: true,
                  children: [
                    for (final u in list)
                      ListTile(
                        leading: UserAvatar(user: u, radius: 22),
                        title: Text(u.name),
                        subtitle: !kShowHandle ? null : Text(
                          '@${u.handle}',
                          textDirection: TextDirection.ltr,
                        ),
                        onTap: () {
                          Navigator.pop(sheetCtx);
                          context.push(AppRoutes.chat, extra: u);
                        },
                      ),
                  ],
                ),
        );
      },
    ),
  );
}
