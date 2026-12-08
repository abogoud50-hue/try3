import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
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
import 'comment_heart.dart';
import 'comment_options_menu.dart';
import '../../../../app_studio.dart';
import '../../../../core/icons/app_icons.dart';
import 'post_options.dart';
import '../../../../core/widgets/motion.dart';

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
  Timer? _tapTimer;
  VoidCallback? _tapCommit;
  PostComment? _tapBase;
  PostComment? _editing;
  final Set<String> _expanded = {};
  final _focus = FocusNode();
  final _hlKey = GlobalKey();
  final Map<String, GlobalKey> _tileKeys = {};
  OptionsMenuCtl? _opt;
  bool _optDown = false;
  Offset _optPos = Offset.zero;

  GlobalKey _tileKey(String id) => _tileKeys.putIfAbsent(id, GlobalKey.new);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    final o = _opt;
    if (o != null) {
      o.entry.remove();
      o.dispose();
    }
    _tapTimer?.cancel();
    _tapCommit?.call();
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

  Future<void> _report(PostComment c) async {
    final reason = await pickReportReason(context);
    if (reason == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(socialRepositoryProvider).reportComment(c.id, reason);
      messenger.showSnackBar(
          const SnackBar(content: Text('تم إرسال البلاغ، شكراً لك')));
    } catch (_) {
      messenger.showSnackBar(const SnackBar(
          content: Text('تعذّر إرسال البلاغ. تأكد من تشغيل update21.sql')));
    }
  }

  /// ضغطة سريعة على القلب: تتغيّر الواجهة فوراً، ويُرسَل الطلب بعد لحظة
  /// ليتمكّن الضغط المزدوج من إلغائها وفتح قائمة التفاعلات.
  void _quickTap(PostComment c, String? kind) {
    final list = _items;
    if (list == null) return;
    final idx = list.indexWhere((x) => x.id == c.id);
    if (idx < 0) return;
    _flushTap();
    final k = kind ?? 'heart';
    final same = c.myReaction == 1 && (c.myKind ?? 'heart') == k;
    final next = same ? 0 : 1;
    final repo = ref.read(socialRepositoryProvider);
    setState(() => list[idx] = c.withReaction(next, k));
    _tapBase = c;
    _tapCommit = () async {
      try {
        await repo.reactToComment(c.id, next, reaction: k);
      } catch (_) {
        if (!mounted) return;
        final i = list.indexWhere((x) => x.id == c.id);
        if (i >= 0) setState(() => list[i] = c);
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('تعذّر التفاعل')));
      }
    };
    _tapTimer = Timer(const Duration(milliseconds: 340), _flushTap);
  }

  /// يرسل الضغطة السريعة المعلّقة (إن وُجدت) فوراً.
  void _flushTap() {
    _tapTimer?.cancel();
    _tapTimer = null;
    final f = _tapCommit;
    _tapCommit = null;
    _tapBase = null;
    f?.call();
  }

  /// ضغطة ثانية: يُلغى أثر الضغطة الأولى دون إرسال أي طلب.
  void _undoQuickTap() {
    final base = _tapBase;
    _tapTimer?.cancel();
    _tapTimer = null;
    _tapCommit = null;
    _tapBase = null;
    final list = _items;
    if (base == null || list == null) return;
    final i = list.indexWhere((x) => x.id == base.id);
    if (i >= 0 && mounted) setState(() => list[i] = base);
  }

  Future<void> _react(PostComment c, int value, [String kind = 'heart']) async {
    _flushTap();
    // نفس التفاعل يزيله، ونوع مختلف يبدّل النوع.
    final same =
        c.myReaction == value && (value != 1 || (c.myKind ?? 'heart') == kind);
    final next = same ? 0 : value;
    final list = _items;
    if (list == null) return;
    final idx = list.indexWhere((x) => x.id == c.id);
    if (idx < 0) return;
    setState(() => list[idx] = c.withReaction(next, kind));
    try {
      await ref.read(socialRepositoryProvider).reactToComment(c.id, next, reaction: kind);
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
      final kind = c.myReaction == 1 ? (c.myKind ?? 'heart') : null;
      // ضغطة واحدة: وضع/إزالة فوراً. ضغطتان سريعتان أو ضغط مطوّل: قائمة
      // التفاعلات المستقيمة. بجانب القلب عدد التفاعلات من جهة الزاوية.
      return Padding(
        padding: const EdgeInsets.only(top: 0, bottom: 6),
        child: CommentHeart(
          kind: kind,
          count: c.likes,
          onTap: () => _quickTap(c, kind),
          onUndoTap: _undoQuickTap,
          onPick: (k) => _react(c, 1, k),
        ),
      );
    }

    return SwipeToReply(
      key: ValueKey(c.id),
      onReply: () => _startReply(c),
      child: GestureDetector(
      behavior: HitTestBehavior.translucent,
      // الضغط على أي مكان من التعليق يفتح الرد
      onTap: () => _startReply(c),
      onLongPressStart: (d) {
        _optDown = true;
        _optPos = d.globalPosition;
        _openOptions(c, isReply: isReply, start: d.globalPosition);
      },
      onLongPressMoveUpdate: (d) {
        _optPos = d.globalPosition;
        _opt?.move(d.globalPosition);
      },
      onLongPressEnd: _optEnd,
      onLongPressCancel: () {
        _optDown = false;
        if (_opt?.dragging ?? false) _optClose();
      },
      child: RepaintBoundary(
        key: _tileKey(c.id),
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
          // الطرف المقابل للصورة: القلب مع عدد التفاعلات بجانبه
          heart(),
        ],
      ),
      ),
      ),
    ),
    );
  }

  /// خيارات التعليق (تعديل/حذف لتعليقي، إبلاغ لغيره): شرائح عائمة بنفس هوية قوائم التطبيق، تُفتح
  /// بالضغط المطوّل مع إمكانية السحب ثم الإفلات لاختيار خيار.
  Future<void> _openOptions(PostComment c,
      {required bool isReply, required Offset start}) async {
    if (_opt != null) return;
    final ro = _tileKeys[c.id]?.currentContext?.findRenderObject();
    if (ro is! RenderRepaintBoundary || !ro.attached || !ro.hasSize) return;
    final rect = ro.localToGlobal(Offset.zero) & ro.size;
    final ratio = MediaQuery.of(context).devicePixelRatio;
    ui.Image? img;
    try {
      img = await ro.toImage(pixelRatio: ratio);
    } catch (_) {}
    if (!mounted || _opt != null) {
      img?.dispose();
      return;
    }
    final meId = ref.read(currentUserProvider).id;
    final mine = c.author.id == meId;
    // صاحب المنشور يحذف تعليقات الآخرين على منشوره (ويبلّغ عنها أيضاً).
    final ownerDelete = !mine &&
        widget.post.author.id == meId &&
        AppStudio.config.value.flag('cmOwnerDelete');
    final items = <OptionItem>[
      if (mine) ...[
        OptionItem(Icons.edit_outlined, 'تعديل', () => _startEdit(c)),
        OptionItem(Icons.delete_outline_rounded, 'حذف', () => _delete(c),
            danger: true),
      ] else ...[
        if (ownerDelete)
          OptionItem(Icons.delete_outline_rounded, 'حذف', () => _delete(c),
              danger: true),
        OptionItem(Icons.flag_outlined, 'إبلاغ', () => _report(c)),
      ],
    ];
    final w = optionChipWidth(context, items);
    final ctl = OptionsMenuCtl(
      tileRect: rect,
      image: img,
      rects: optionRects(context, rect, items.length, w, isReply ? 74 : 62),
      items: items,
      start: start,
      dragging: _optDown,
      onSelect: _optSelect,
      onClose: _optClose,
    );
    _opt = ctl;
    ctl.entry = OverlayEntry(builder: ctl.build);
    Overlay.of(context, rootOverlay: true).insert(ctl.entry);
    HapticFeedback.mediumImpact();
    if (_optDown) ctl.move(_optPos);
  }

  void _optClose() {
    final c = _opt;
    if (c == null) return;
    _opt = null;
    c.entry.remove();
    WidgetsBinding.instance.addPostFrameCallback((_) => c.dispose());
  }

  void _optSelect(int i) {
    final c = _opt;
    if (c == null) return;
    final item = c.items[i];
    _optClose();
    HapticFeedback.selectionClick();
    item.onTap();
  }

  void _optEnd(LongPressEndDetails d) {
    _optDown = false;
    final c = _opt;
    if (c == null) return;
    c.dragging = false;
    final h = c.hot.value;
    if (h != null) {
      _optSelect(h);
    } else if ((d.globalPosition - c.start).distance > 45) {
      _optClose();
    }
    // رُفع الإصبع دون تحريك: تبقى القائمة مفتوحة ليُضغط على خيار.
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
            const SizedBox(height: 6),
            Expanded(
              child: items == null
                  ? const SkeletonList()
                  : items.isEmpty
                      ? Center(
                          child: Text('لا توجد تعليقات بعد',
                              style: TextStyle(color: context.muted)),
                        )
                      : ListView(children: _threads(items)),
            ),
            const SizedBox(height: 6),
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
                        borderRadius: BorderRadius.circular(dsL),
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
                  FlyingSendButton(
                    controller: _ctrl,
                    onPressed: _sending ? null : _send,
                    color: context.colors.primary,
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
