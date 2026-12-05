import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/theme_x.dart';
import '../../../../core/utils/time_ago.dart';
import '../../../../core/widgets/open_profile.dart';
import '../../../../core/widgets/post_content.dart';
import '../../../../core/widgets/user_avatar.dart';
import '../../../../data/models/post.dart';
import '../../../../data/models/post_comment.dart';
import '../../../../data/providers.dart';
import '../../application/feed_notifier.dart';
import '../../../../core/icons/app_icons.dart';

Future<void> showCommentsSheet(
  BuildContext context,
  Post post, {
  String? highlightCommentId,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) =>
        CommentsSheet(post: post, highlightCommentId: highlightCommentId),
  );
}

class CommentsSheet extends ConsumerStatefulWidget {
  const CommentsSheet({
    super.key,
    required this.post,
    this.highlightCommentId,
  });

  final Post post;
  final String? highlightCommentId;

  @override
  ConsumerState<CommentsSheet> createState() => _CommentsSheetState();
}

class _CommentsSheetState extends ConsumerState<CommentsSheet> {
  final _ctrl = TextEditingController();
  List<PostComment>? _items;
  bool _sending = false;
  final _hlKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final list =
          await ref.read(socialRepositoryProvider).comments(widget.post.id);
      if (!mounted) return;
      setState(() => _items = list);
      if (widget.highlightCommentId != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final c = _hlKey.currentContext;
          if (c != null) {
            Scrollable.ensureVisible(c, alignment: 0.3,
                duration: const Duration(milliseconds: 300));
          }
        });
      }
    } catch (_) {
      if (mounted) setState(() => _items = const []);
    }
  }

  Future<void> _send() async {
    final text = _ctrl.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await ref.read(socialRepositoryProvider).addComment(widget.post.id, text);
      _ctrl.clear();
      ref.read(feedProvider.notifier).bumpComments(widget.post.id);
      await _load();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذّر إرسال التعليق')),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.7,
        child: Column(
          children: [
            const Text('التعليقات',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    GestureDetector(
                      onTap: () => openUserProfile(context, widget.post.author),
                      child: Text(widget.post.author.name,
                          style:
                              const TextStyle(fontWeight: FontWeight.w800)),
                    ),
                    MentionText(widget.post.text, maxLines: 3),
                  ],
                ),
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: items == null
                  ? const Center(child: CircularProgressIndicator())
                  : items.isEmpty
                      ? Center(
                          child: Text('لا توجد تعليقات بعد',
                              style: TextStyle(color: context.muted)),
                        )
                      : ListView(
                          children: [
                            for (final c in items)
                              Container(
                                key: c.id == widget.highlightCommentId
                                    ? _hlKey
                                    : null,
                                color: c.id == widget.highlightCommentId
                                    ? context.colors.primary.withAlpha(28)
                                    : null,
                                child: ListTile(
                                  leading: UserAvatar(
                                      user: c.author,
                                      radius: 18,
                                      openProfile: true),
                                  title: GestureDetector(
                                    onTap: () =>
                                        openUserProfile(context, c.author),
                                    child: Text(c.author.name,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w800)),
                                  ),
                                  subtitle: MentionText(c.text),
                                  trailing: Text(timeAgoAr(c.createdAt),
                                      style: context.textStyles.labelSmall
                                          ?.copyWith(color: context.muted)),
                                ),
                              ),
                          ],
                        ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _ctrl,
                      maxLength: 500,
                      decoration: const InputDecoration(
                        hintText: 'اكتب تعليقاً...',
                        counterText: '',
                      ),
                      onSubmitted: (_) => _send(),
                    ),
                  ),
                  IconButton(
                    onPressed: _sending ? null : _send,
                    icon: const AppIcon(Icons.send_rounded),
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
