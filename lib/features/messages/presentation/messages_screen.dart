import '../../../core/config/features.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app_studio.dart';
import '../../../core/router/app_router.dart';

import '../../../core/widgets/user_avatar.dart';
import '../../../data/providers.dart';
import 'chat_widgets.dart';
import '../../../core/icons/app_icons.dart';
import '../../../core/widgets/motion.dart';

class MessagesScreen extends ConsumerWidget {
  const MessagesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final conversations = ref.watch(conversationsProvider);

    return StudioBuilder(builder: (context, cfg) {
      final sectionTitle = cfg.sections
          .firstWhere((s) => s.id == 'messages',
              orElse: () => SectionCfg('messages', 'الرسائل', 'chat'))
          .title;
      return Scaffold(
        appBar: AppBar(
          title: Text(sectionTitle),
          actions: [
            if (cfg.flag('msShowNewBtn'))
              IconButton(
                onPressed: () => _newChat(context),
                icon: AppIcon(newChatIcon(cfg)),
              ),
            const SizedBox(width: 8),
          ],
        ),
        body: conversations.when(
          loading: () => const SkeletonList(),
          error: (e, _) => const Center(child: Text('تعذّر تحميل المحادثات')),
          data: (items) {
            if (items.isEmpty) return chatHint(context, cfg.str('msEmptyText'));
            final indent = cfg.dbl('msRowPadH') + cfg.dbl('msAvatarRadius') * 2 + 12;
            return ListView.separated(
              padding: const EdgeInsets.only(bottom: 24),
              itemCount: items.length,
              separatorBuilder: (context, i) => cfg.flag('msDivider')
                  ? Divider(indent: indent, endIndent: 20)
                  : const SizedBox.shrink(),
              itemBuilder: (context, i) => ConversationTileView(
                conversation: items[i],
                onTap: () =>
                    context.push(AppRoutes.chat, extra: items[i].user),
              ),
            );
          },
        ),
      );
    });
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
