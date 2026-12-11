import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/theme_x.dart';
import '../../../data/models/group_post.dart';
import '../../../data/providers.dart';
import 'group_screen.dart';

/// المنشور مع ردوده (ساحة النقاش).
class GroupThreadScreen extends ConsumerStatefulWidget {
  const GroupThreadScreen({
    super.key,
    required this.groupId,
    required this.post,
    required this.member,
  });

  final String groupId;
  final GroupPost post;
  final bool member;

  @override
  ConsumerState<GroupThreadScreen> createState() => _GroupThreadScreenState();
}

class _GroupThreadScreenState extends ConsumerState<GroupThreadScreen> {
  final _text = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final body = _text.text.trim();
    if (body.isEmpty || _busy) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(communityRepositoryProvider)
          .addGroupReply(widget.post.id, body);
      if (!mounted) return;
      _text.clear();
      ref.invalidate(groupRepliesProvider(widget.post.id));
      ref.invalidate(groupPostsProvider(widget.groupId));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('تعذّر إرسال الرد')));
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    // نسخة محدّثة من المنشور (أصوات الاستطلاع).
    var post = widget.post;
    for (final p
        in ref.watch(groupPostsProvider(widget.groupId)).valueOrNull ??
            const <GroupPost>[]) {
      if (p.id == post.id) post = p;
    }
    final replies = ref.watch(groupRepliesProvider(post.id));

    return Scaffold(
      appBar: AppBar(title: Text(post.kind.label)),
      body: Column(children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              GroupPostCard(
                post: post,
                groupId: widget.groupId,
                member: widget.member,
                inThread: true,
              ),
              ...replies.when(
 skipLoadingOnReload: true,
                loading: () => const [
                  Center(child: CircularProgressIndicator()),
                ],
                error: (_, __) => [
                  Text('تعذّر تحميل الردود',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: context.muted)),
                ],
                data: (list) => [
                  if (list.isEmpty)
                    Text('لا ردود بعد',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: context.muted)),
                  for (final r in list)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          GroupAuthorLine(user: r.author, time: r.createdAt),
                          Padding(
                            padding: const EdgeInsetsDirectional.only(
                                start: 46, top: 4),
                            child: Text(r.body),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        if (widget.member)
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
              child: Row(children: [
                Expanded(
                  child: TextField(
                    controller: _text,
                    maxLength: 1000,
                    minLines: 1,
                    maxLines: 4,
                    decoration: const InputDecoration(
                        hintText: 'اكتب ردك', counterText: ''),
                  ),
                ),
                IconButton(
                  tooltip: 'إرسال',
                  onPressed: _busy ? null : _send,
                  icon: const Icon(Icons.send_rounded),
                ),
              ]),
            ),
          )
        else
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Text('انضم إلى المجموعة لتشارك',
                  style: TextStyle(color: context.muted)),
            ),
          ),
      ]),
    );
  }
}
