import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/theme_x.dart';
import '../../../data/models/group_post.dart';
import '../../../data/providers.dart';

/// إنشاء منشور داخل مجموعة: عادي أو ساحة نقاش أو استطلاع رأي.
class GroupComposerSheet extends ConsumerStatefulWidget {
  const GroupComposerSheet({super.key, required this.groupId});

  final String groupId;

  @override
  ConsumerState<GroupComposerSheet> createState() => _GroupComposerSheetState();
}

class _GroupComposerSheetState extends ConsumerState<GroupComposerSheet> {
  GroupPostKind _kind = GroupPostKind.post;
  final _title = TextEditingController();
  final _body = TextEditingController();
  final _options = [TextEditingController(), TextEditingController()];
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    for (final o in _options) {
      o.dispose();
    }
    super.dispose();
  }

  List<String> get _filled => [
        for (final o in _options)
          if (o.text.trim().isNotEmpty) o.text.trim(),
      ];

  bool get _valid => switch (_kind) {
        GroupPostKind.post => _body.text.trim().isNotEmpty,
        GroupPostKind.discussion => _title.text.trim().isNotEmpty,
        GroupPostKind.poll =>
          _title.text.trim().isNotEmpty && _filled.length >= 2,
      };

  Future<void> _publish() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(communityRepositoryProvider).createGroupPost(
            widget.groupId,
            kind: _kind,
            title: _kind == GroupPostKind.post ? '' : _title.text.trim(),
            body: _kind == GroupPostKind.poll ? '' : _body.text.trim(),
            options: _kind == GroupPostKind.poll ? _filled : const [],
          );
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'تعذّر النشر، حاول مرة أخرى';
        });
      }
    }
  }

  Widget _field(TextEditingController c, String label,
          {int max = 150, int lines = 1}) =>
      Padding(
        padding: const EdgeInsets.only(top: 10),
        child: TextField(
          controller: c,
          maxLength: max,
          minLines: lines,
          maxLines: lines == 1 ? 1 : 8,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(labelText: label),
        ),
      );

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(
            20, 0, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SegmentedButton<GroupPostKind>(
                showSelectedIcon: false,
                segments: [
                  for (final k in GroupPostKind.values)
                    ButtonSegment(value: k, label: Text(k.label)),
                ],
                selected: {_kind},
                onSelectionChanged: (s) => setState(() => _kind = s.first),
              ),
              if (_kind == GroupPostKind.post)
                _field(_body, 'ماذا تريد أن تشارك؟', max: 3000, lines: 4),
              if (_kind == GroupPostKind.discussion) ...[
                _field(_title, 'موضوع النقاش'),
                _field(_body, 'تفاصيل (اختياري)', max: 3000, lines: 3),
              ],
              if (_kind == GroupPostKind.poll) ...[
                _field(_title, 'السؤال'),
                for (var i = 0; i < _options.length; i++)
                  _field(_options[i], 'الخيار ${i + 1}', max: 80),
                if (_options.length < 6)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                      onPressed: () => setState(
                          () => _options.add(TextEditingController())),
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('إضافة خيار'),
                    ),
                  ),
              ],
              if (_error != null)
                Text(_error!, style: TextStyle(color: context.colors.error)),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _valid && !_busy ? _publish : null,
                child: const Text('نشر'),
              ),
            ],
          ),
        ),
      );
}
