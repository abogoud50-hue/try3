import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/icons/app_icons.dart';
import '../../../core/router/app_router.dart';
import '../../../data/models/conversation.dart';
import '../../../data/providers.dart';
import 'chat_widgets.dart';

/// أرشيف المحادثات. يُحفظ على هذا الجهاز فقط (بمعرّف الطرف الآخر).
class ChatArchive {
  const ChatArchive._();

  static final ValueNotifier<Set<String>> ids = ValueNotifier(<String>{});
  static const _key = 'archived_chats';
  static bool _loaded = false;

  static Future<void> init() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final p = await SharedPreferences.getInstance();
      ids.value = (p.getStringList(_key) ?? const <String>[]).toSet();
    } catch (_) {}
  }

  static Future<void> _save() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setStringList(_key, ids.value.toList());
    } catch (_) {}
  }

  static Future<void> archive(String userId) async {
    ids.value = {...ids.value, userId};
    await _save();
  }

  static Future<void> unarchive(String userId) async {
    ids.value = ids.value.where((e) => e != userId).toSet();
    await _save();
  }
}

/// قائمة سفلية للضغط المطوّل على محادثة: أرشفة أو إلغاء أرشفة.
void showArchiveSheet(BuildContext context, Conversation c,
    {required bool archived}) {
  showModalBottomSheet<void>(
    useRootNavigator: true,
    context: context,
    showDragHandle: true,
    builder: (sheetCtx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: AppIcon(archived
                ? Icons.unarchive_outlined
                : Icons.archive_outlined),
            title: Text(archived ? 'إلغاء الأرشفة' : 'أرشفة المحادثة',
                style: const TextStyle(fontWeight: FontWeight.w700)),
            onTap: () {
              Navigator.pop(sheetCtx);
              if (archived) {
                ChatArchive.unarchive(c.user.id);
              } else {
                ChatArchive.archive(c.user.id);
              }
            },
          ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
}

class ArchivedChatsScreen extends ConsumerStatefulWidget {
  const ArchivedChatsScreen({super.key});

  @override
  ConsumerState<ArchivedChatsScreen> createState() =>
      _ArchivedChatsScreenState();
}

class _ArchivedChatsScreenState extends ConsumerState<ArchivedChatsScreen> {
  @override
  Widget build(BuildContext context) {
    final conversations = ref.watch(conversationsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('الأرشيف')),
      body: ValueListenableBuilder<Set<String>>(
        valueListenable: ChatArchive.ids,
        builder: (context, archived, _) => conversations.when(
 skipLoadingOnReload: true,
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => const Center(child: Text('تعذّر تحميل المحادثات')),
          data: (all) {
            final items =
                all.where((c) => archived.contains(c.user.id)).toList();
            if (items.isEmpty) {
              return chatHint(context, 'لا توجد محادثات مؤرشفة');
            }
            return ListView.builder(
              padding: const EdgeInsets.only(bottom: 24),
              itemCount: items.length,
              itemBuilder: (context, i) => ConversationTileView(
                conversation: items[i],
                onTap: () =>
                    context.push(AppRoutes.chat, extra: items[i].user),
                onLongPress: () =>
                    showArchiveSheet(context, items[i], archived: true),
              ),
            );
          },
        ),
      ),
    );
  }
}
