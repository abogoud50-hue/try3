import '../../../core/widgets/loading_badge.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/platform_drawer.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app_studio.dart';
import '../../../core/icons/app_icons.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/theme_x.dart';
import '../../../core/widgets/app_logo.dart';
import '../../../core/widgets/motion.dart';
import '../../../data/models/conversation.dart';
import '../../../data/providers.dart';
import 'chat_archive.dart';
import 'chat_settings_drawer.dart';
import 'chat_widgets.dart';

class MessagesScreen extends ConsumerStatefulWidget {
  const MessagesScreen({super.key});

  @override
  ConsumerState<MessagesScreen> createState() => _MessagesScreenState();
}

class _MessagesScreenState extends ConsumerState<MessagesScreen> {
  final _searchCtrl = TextEditingController();
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  String _query = '';

  @override
  void initState() {
    super.initState();
    ChatArchive.init();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<Conversation> _filter(List<Conversation> items, Set<String> archived) {
    final visible = items.where((c) => !archived.contains(c.user.id)).toList();
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return visible;
    return visible.where((c) {
      return c.user.name.toLowerCase().contains(q) ||
          c.user.handle.toLowerCase().contains(q) ||
          c.lastMessage.toLowerCase().contains(q);
    }).toList();
  }

  Widget _searchBar(BuildContext context) {
    final cs = context.colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: SizedBox(
        height: 38,
        child: TextField(
          controller: _searchCtrl,
          onChanged: (v) => setState(() => _query = v),
          textInputAction: TextInputAction.search,
          style: const TextStyle(fontSize: 14),
          decoration: InputDecoration(
            hintText: 'ابحث في الرسائل',
            hintStyle: TextStyle(fontSize: 14, color: context.muted),
            isDense: true,
            filled: true,
            fillColor: cs.surfaceContainerHighest.withAlpha(110),
            contentPadding: const EdgeInsets.symmetric(vertical: 0),
            prefixIcon: AppIcon(Icons.search_rounded,
                size: 20, color: context.muted),
            prefixIconConstraints:
                const BoxConstraints(minWidth: 40, minHeight: 38),
            suffixIcon: _query.isEmpty
                ? null
                : GestureDetector(
                    onTap: () {
                      _searchCtrl.clear();
                      setState(() => _query = '');
                    },
                    child: AppIcon(Icons.close_rounded,
                        size: 18, color: context.muted),
                  ),
            suffixIconConstraints:
                const BoxConstraints(minWidth: 40, minHeight: 38),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(20),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(20),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(20),
              borderSide: BorderSide(color: cs.primary.withAlpha(120)),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final conversations = ref.watch(conversationsProvider);

    return StudioBuilder(builder: (context, cfg) {
      final sectionTitle = cfg.sections
          .firstWhere((s) => s.id == 'messages',
              orElse: () => SectionCfg('messages', 'الرسائل', 'chat'))
          .title;
      final logoH = 30 * cfg.dbl('logoScale') + 20;
      return Scaffold(
        key: _scaffoldKey,
        endDrawer: const ChatSettingsDrawer(),
        appBar: AppBar(
          leading: const DrawerButton2(),
          centerTitle: false,
          toolbarHeight: logoH > kToolbarHeight ? logoH : kToolbarHeight,
          title: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const AppLogo(size: 30, showWordmark: false),
              const SizedBox(width: 10),
              Flexible(
                child: Text(sectionTitle, overflow: TextOverflow.ellipsis),
              ),
            ],
          ),
          actions: [
            IconButton(
              tooltip: 'الإعدادات',
              onPressed: () => _scaffoldKey.currentState?.openEndDrawer(),
              icon: const AppIcon(Icons.settings_outlined),
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: Column(
          children: [
            _searchBar(context),
            Expanded(
              child: ValueListenableBuilder<Set<String>>(
                valueListenable: ChatArchive.ids,
                builder: (context, archived, _) => conversations.when(
 skipLoadingOnReload: true,
                  loading: () => const Center(child: LoadingBadge()),
                  error: (e, _) =>
                      const Center(child: Text('تعذّر تحميل المحادثات')),
                  data: (all) {
                    if (all.isEmpty) {
                      return chatHint(context, cfg.str('msEmptyText'));
                    }
                    final items = _filter(all, archived);
                    if (items.isEmpty) {
                      return chatHint(
                          context,
                          _query.trim().isEmpty
                              ? 'كل محادثاتك في الأرشيف'
                              : 'لا توجد نتائج');
                    }
                    final indent = cfg.dbl('msRowPadH') +
                        cfg.dbl('msAvatarRadius') * 2 +
                        12;
                    return ListView.separated(
                      padding: const EdgeInsets.only(bottom: 24),
                      itemCount: items.length,
                      separatorBuilder: (context, i) => cfg.flag('msDivider')
                          ? Divider(indent: indent, endIndent: 20)
                          : const SizedBox.shrink(),
                      itemBuilder: (context, i) => Dismissible(
                        key: ValueKey('conv-${items[i].user.id}'),
                        // سحب لأرشفة المحادثة.
                        background: Container(
                          color: Theme.of(context).colorScheme.primary,
                          alignment: AlignmentDirectional.centerStart,
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          child: const Icon(Icons.archive_outlined,
                              color: Colors.white),
                        ),
                        secondaryBackground: Container(
                          color: Theme.of(context).colorScheme.primary,
                          alignment: AlignmentDirectional.centerEnd,
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          child: const Icon(Icons.archive_outlined,
                              color: Colors.white),
                        ),
                        onDismissed: (_) => ChatArchive.archive(items[i].user.id),
                        child: ConversationTileView(
                          conversation: items[i],
                          onTap: () => context
                              .push(AppRoutes.chat, extra: items[i].user),
                          onLongPress: () => showArchiveSheet(context, items[i],
                              archived: false),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      );
    });
  }
}
