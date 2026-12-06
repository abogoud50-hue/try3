import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/theme_x.dart';
import '../../../../core/utils/time_ago.dart';
import '../../../../core/utils/arabic_numbers.dart';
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
      useRootNavigator: true,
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
  PostComment? _replyTo;
  final _focus = FocusNode();
  final _hlKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _focus.dispose();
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
      // الرد على رد يُربط بالتعليق الأصلي (مستوى واحد)
      final parent = _replyTo == null
          ? null
          : (_replyTo!.parentId ?? _replyTo!.id);
      await ref
          .read(socialRepositoryProvider)
          .addComment(widget.post.id, text, parentId: parent);
      _ctrl.clear();
      _replyTo = null;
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

  Future<void> _react(PostComment c, int value) async {
    final next = c.myReaction == value ? 0 : value;
    final list = _items;
    if (list == null) return;
    final idx = list.indexWhere((x) => x.id == c.id);
    if (idx < 0) return;
    setState(() => list[idx] = c.withReaction(next));
    try {
      await ref.read(socialRepositoryProvider).reactToComment(c.id, next);
    } catch (_) {
      if (!mounted) return;
      setState(() => list[idx] = c);
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('تعذّر التفاعل')));
    }
  }

  void _startReply(PostComment c) {
    setState(() => _replyTo = c);
    _focus.requestFocus();
  }

  Widget _tile(PostComment c, {required bool isReply}) {
    final hl = c.id == widget.highlightCommentId;
    Widget action(IconData icon, bool on, int n, VoidCallback onTap) =>
        InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppIcon(icon,
                    size: 17,
                    color: on ? context.colors.primary : context.muted),
                if (n > 0) ...[
                  const SizedBox(width: 3),
                  Text(toArabicDigits(n),
                      style: context.textStyles.labelSmall?.copyWith(
                          color: on ? context.colors.primary : context.muted)),
                ],
              ],
            ),
          ),
        );

    return Container(
      key: hl ? _hlKey : null,
      color: hl ? context.colors.primary.withAlpha(28) : null,
      padding: EdgeInsetsDirectional.only(
          start: isReply ? 52 : 16, end: 16, top: 8, bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          UserAvatar(
              user: c.author, radius: isReply ? 14 : 18, openProfile: true),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: GestureDetector(
                        onTap: () => openUserProfile(context, c.author),
                        child: Text(c.author.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style:
                                const TextStyle(fontWeight: FontWeight.w800)),
                      ),
                    ),
                    Text(' ${timeAgoAr(c.createdAt)}',
                        style: context.textStyles.labelSmall
                            ?.copyWith(color: context.muted)),
                  ],
                ),
                const SizedBox(height: 2),
                MentionText(c.text),
                Row(
                  children: [
                    action(
                        c.myReaction == 1
                            ? Icons.thumb_up_alt_rounded
                            : Icons.thumb_up_alt_outlined,
                        c.myReaction == 1,
                        c.likes,
                        () => _react(c, 1)),
                    action(
                        c.myReaction == -1
                            ? Icons.thumb_down_alt_rounded
                            : Icons.thumb_down_alt_outlined,
                        c.myReaction == -1,
                        c.dislikes,
                        () => _react(c, -1)),
                    TextButton(
                      style: TextButton.styleFrom(
                        minimumSize: const Size(0, 30),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        foregroundColor: context.muted,
                      ),
                      onPressed: () => _startReply(c),
                      child: const Text('رد'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _threads(List<PostComment> items) {
    final byParent = <String, List<PostComment>>{};
    final roots = <PostComment>[];
    final ids = {for (final c in items) c.id};
    for (final c in items) {
      final p = c.parentId;
      if (p != null && ids.contains(p)) {
        (byParent[p] ??= []).add(c);
      } else {
        roots.add(c);
      }
    }
    return [
      for (final r in roots) ...[
        _tile(r, isReply: false),
        for (final x in byParent[r.id] ?? const <PostComment>[])
          _tile(x, isReply: true),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final h = MediaQuery.of(context).size.height;
    // يمتد لأعلى الشاشة، إلا إذا كان العدد قليلاً
    final wanted =
        items == null ? h * 0.6 : 170.0 + items.length * 92 + (_replyTo != null ? 40 : 0);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: wanted.clamp(h * 0.4, h).toDouble(),
        child: Column(
          children: [
            const Text('التعليقات',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 8),
            const Divider(height: 1),
            Expanded(
              child: items == null
                  ? const Center(child: CircularProgressIndicator())
                  : items.isEmpty
                      ? Center(
                          child: Text('لا توجد تعليقات بعد',
                              style: TextStyle(color: context.muted)),
                        )
                      : ListView(children: _threads(items)),
            ),
            const Divider(height: 1),
            if (_replyTo != null)
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(16, 6, 4, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: Text('رد على ${_replyTo!.author.firstName}',
                          style: context.textStyles.labelMedium
                              ?.copyWith(color: context.muted)),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: () => setState(() => _replyTo = null),
                      icon: const AppIcon(Icons.close_rounded, size: 18),
                    ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _ctrl,
                      focusNode: _focus,
                      maxLength: 500,
                      style: const TextStyle(fontSize: 14),
                      decoration: InputDecoration(
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 9),
                        hintText: _replyTo == null ? 'اكتب تعليقاً...' : 'اكتب رداً...',
                        counterText: '',
                      ),
                      onSubmitted: (_) => _send(),
                    ),
                  ),
                  IconButton(
                    onPressed: _sending ? null : _send,
                    visualDensity: VisualDensity.compact,
                    icon: const AppIcon(Icons.send_rounded, size: 20),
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
