import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
  DateTime? _lastHeartTap;
  PostComment? _editing;
  final Set<String> _expanded = {};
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
      setState(() {
        _items = list;
        final hl = widget.highlightCommentId;
        if (hl != null) {
          for (final c in list) {
            if (c.id == hl && c.parentId != null) _expanded.add(c.parentId!);
          }
        }
      });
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
    var text = _ctrl.text.trim();
    if (text.isEmpty || _sending) return;
    final repo = ref.read(socialRepositoryProvider);
    setState(() => _sending = true);
    try {
      final editing = _editing;
      if (editing != null) {
        await repo.editComment(editing.id, text);
        final list = _items;
        final idx = list?.indexWhere((x) => x.id == editing.id) ?? -1;
        if (list != null && idx >= 0) list[idx] = list[idx].withText(text);
        _ctrl.clear();
        _editing = null;
      } else {
        final target = _replyTo;
        String? parent;
        if (target != null) {
          // الرد على رد يُربط بالتعليق الأصلي (مستوى واحد) مع وسم صاحب التعليق
          parent = target.parentId ?? target.id;
          final tag = '@${target.author.handle}';
          if (target.author.handle.isNotEmpty && !text.startsWith(tag)) {
            text = '$tag $text';
          }
          if (text.trim() == tag) {
            setState(() => _sending = false);
            return;
          }
        }
        await repo.addComment(widget.post.id, text, parentId: parent);
        _ctrl.clear();
        _replyTo = null;
        if (parent != null) _expanded.add(parent);
        ref.read(feedProvider.notifier).bumpComments(widget.post.id);
        await _load();
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(_editing != null
                  ? 'تعذّر تعديل التعليق. تأكد من تشغيل update12.sql'
                  : 'تعذّر إرسال التعليق')),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _delete(PostComment c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف التعليق؟'),
        content: Text(c.parentId == null
            ? 'سيُحذف التعليق مع كل الردود عليه.'
            : 'لا يمكن التراجع عن الحذف.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('حذف')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(socialRepositoryProvider).deleteComment(c.id);
      final list = _items;
      if (list == null || !mounted) return;
      final removed = list.where((x) => x.id == c.id || x.parentId == c.id).length;
      setState(() {
        list.removeWhere((x) => x.id == c.id || x.parentId == c.id);
        if (_replyTo?.id == c.id) _replyTo = null;
        if (_editing?.id == c.id) _editing = null;
      });
      ref.read(feedProvider.notifier).bumpComments(widget.post.id, -removed);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('تعذّر حذف التعليق')));
      }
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
    setState(() {
      _replyTo = c;
      _editing = null;
    });
    // وسم تلقائي لصاحب التعليق في بداية الرد
    final tag = c.author.handle.isEmpty ? '' : '@${c.author.handle} ';
    _ctrl.value = TextEditingValue(
      text: tag,
      selection: TextSelection.collapsed(offset: tag.length),
    );
    _focus.requestFocus();
  }

  void _startEdit(PostComment c) {
    setState(() {
      _editing = c;
      _replyTo = null;
    });
    _ctrl.value = TextEditingValue(
      text: c.text,
      selection: TextSelection.collapsed(offset: c.text.length),
    );
    _focus.requestFocus();
  }

  void _cancelCompose() {
    setState(() {
      _replyTo = null;
      _editing = null;
    });
    _ctrl.clear();
  }

  Widget _tile(PostComment c, {required bool isReply, bool tight = false}) {
    final hl = c.id == widget.highlightCommentId;
    // قلب على طرف التعليق المقابل للصورة (نمط إنستغرام).
    Widget heart() {
      final on = c.myReaction == 1;
      // الضغطتان: على منطقة واسعة حول القلب.
      // الضغطة الواحدة: على القلب نفسه فقط (بمسافة إصبع) وبلا تأخير.
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onDoubleTap: () => _react(c, 1),
        child: SizedBox(
          width: 52,
          child: Padding(
            padding: const EdgeInsets.only(top: 0, bottom: 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    // ضغطتان سريعتان على القلب تُحسبان ضغطة واحدة
                    final now = DateTime.now();
                    final last = _lastHeartTap;
                    _lastHeartTap = now;
                    if (last != null &&
                        now.difference(last).inMilliseconds < 350) {
                      return;
                    }
                    _react(c, 1);
                  },
                  child: SizedBox(
                    width: 40,
                    height: 36,
                    child: Center(
                      child: AppIcon(
                        on
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        size: 18,
                        color: on ? Colors.redAccent : context.muted,
                      ),
                    ),
                  ),
                ),
                if (c.likes > 0)
                  Transform.translate(
                    offset: const Offset(0, -8),
                    child: Text(toArabicDigits(c.likes),
                        style: context.textStyles.labelSmall?.copyWith(
                            color: on ? Colors.redAccent : context.muted)),
                  ),
              ],
            ),
          ),
        ),
      );
    }

    final mine = c.author.id == ref.watch(currentUserProvider).id;

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      // الضغط على أي مكان من التعليق يفتح الرد
      onTap: () => _startReply(c),
      onLongPress: mine ? () => _showOptions(c) : null,
      child: Container(
      key: hl ? _hlKey : null,
      color: hl ? context.colors.primary.withAlpha(28) : null,
      padding: EdgeInsetsDirectional.only(
          start: isReply ? 40 : 16,
          end: 4,
          top: isReply ? 4 : 8,
          bottom: (isReply || tight) ? 0 : 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          UserAvatar(
              user: c.author, radius: isReply ? 13 : 18, openProfile: true),
          SizedBox(width: isReply ? 8 : 10),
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
                    if (c.editedAt != null)
                      Text(' · معدّل',
                          style: context.textStyles.labelSmall
                              ?.copyWith(color: context.muted)),
                  ],
                ),
                const SizedBox(height: 2),
                MentionText(c.text),
                // زر «رد» للإرشاد؛ والضغط على أي مكان من التعليق يفتح الرد أيضاً
                TextButton(
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 26),
                    padding: EdgeInsets.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    alignment: AlignmentDirectional.centerStart,
                    foregroundColor: context.muted,
                  ),
                  onPressed: () => _startReply(c),
                  child: const Text('رد'),
                ),
              ],
            ),
          ),
          // الطرف المقابل للصورة: القلب (الخيارات بالضغط المطوّل فقط)
          heart(),
        ],
      ),
      ),
    );
  }

  /// خيارات تعليقي (تعديل/حذف): تُفتح بزر الخيارات أو بالضغط المطوّل.
  Future<void> _showOptions(PostComment c) async {
    HapticFeedback.mediumImpact();
    final v = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const AppIcon(Icons.edit_outlined),
              title: const Text('تعديل'),
              onTap: () => Navigator.pop(ctx, 'edit'),
            ),
            ListTile(
              leading: AppIcon(Icons.delete_outline_rounded,
                  color: Theme.of(ctx).colorScheme.error),
              title: Text('حذف',
                  style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
              onTap: () => Navigator.pop(ctx, 'delete'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || v == null) return;
    if (v == 'edit') {
      _startEdit(c);
    } else {
      _delete(c);
    }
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
        _tile(r,
            isReply: false,
            tight: (byParent[r.id] ?? const <PostComment>[]).isNotEmpty),
        if ((byParent[r.id] ?? const <PostComment>[]).isNotEmpty) ...[
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 40, end: 16),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 24),
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: () => setState(() => _expanded.contains(r.id)
                    ? _expanded.remove(r.id)
                    : _expanded.add(r.id)),
                icon: AppIcon(
                    _expanded.contains(r.id)
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    size: 18),
                label: Text(_expanded.contains(r.id)
                    ? 'إخفاء الردود'
                    : 'عرض الردود (${toArabicDigits(byParent[r.id]!.length)})'),
              ),
            ),
          ),
          if (_expanded.contains(r.id))
            for (final x in byParent[r.id]!) _tile(x, isReply: true),
        ],
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final h = MediaQuery.of(context).size.height;
    // يمتد لأعلى الشاشة، إلا إذا كان العدد قليلاً
    final wanted =
        items == null ? h * 0.6 : 170.0 + items.length * 92 + ((_replyTo != null || _editing != null) ? 40 : 0);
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
            if (_replyTo != null || _editing != null)
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(16, 6, 4, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                          _editing != null
                              ? 'تعديل التعليق'
                              : 'رد على ${_replyTo!.author.firstName}',
                          style: context.textStyles.labelMedium
                              ?.copyWith(color: context.muted)),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: _cancelCompose,
                      icon: const AppIcon(Icons.close_rounded, size: 18),
                    ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 4, 12),
              child: Row(
                children: [
                  // الحقل: الصورة داخله، بحواف أكبر قليلاً من استدارة الصورة
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        color: context.colors.surface,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: context.hairline),
                      ),
                      child: Row(
                        children: [
                          UserAvatar(
                              user: ref.watch(currentUserProvider),
                              radius: 17),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: _ctrl,
                              focusNode: _focus,
                              maxLength: 500,
                              style: const TextStyle(fontSize: 14),
                              decoration: InputDecoration(
                                isDense: true,
                                filled: false,
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                contentPadding:
                                    const EdgeInsets.symmetric(vertical: 10),
                                hintText: _editing != null
                                    ? 'عدّل تعليقك...'
                                    : _replyTo == null
                                        ? 'اكتب تعليقاً...'
                                        : 'اكتب رداً...',
                                hintStyle: TextStyle(color: context.muted),
                                counterText: '',
                              ),
                              onSubmitted: (_) => _send(),
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                      ),
                    ),
                  ),
                  // الإرسال خارج الحقل
                  IconButton(
                    onPressed: _sending ? null : _send,
                    icon: AppIcon(Icons.send_rounded,
                        size: 22, color: context.colors.primary),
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
