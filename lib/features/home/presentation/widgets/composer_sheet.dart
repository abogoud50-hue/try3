import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/theme/theme_x.dart';
import '../../../../core/widgets/post_content.dart';
import '../../../../core/widgets/user_avatar.dart';
import '../../../../data/models/app_user.dart';
import '../../../../data/providers.dart';
import '../../application/feed_notifier.dart';
import '../../../../core/icons/app_icons.dart';

Future<void> showComposerSheet(BuildContext context) {
  return showModalBottomSheet<void>(
      useRootNavigator: true,
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => const ComposerSheet(),
  );
}

class ComposerSheet extends ConsumerStatefulWidget {
  const ComposerSheet({super.key});

  @override
  ConsumerState<ComposerSheet> createState() => _ComposerSheetState();
}

class _ComposerSheetState extends ConsumerState<ComposerSheet> {
  static const int _maxLength = 280;
  final _controller = TextEditingController();
  bool _publishing = false;
  String _visibility = 'public';
  Uint8List? _imageBytes;
  String _imageMime = 'image/jpeg';
  String _ratio = 'auto';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  static String _mimeOf(XFile x) {
    final m = x.mimeType;
    if (m != null && m.startsWith('image/')) return m;
    final n = x.name.toLowerCase();
    if (n.endsWith('.png')) return 'image/png';
    if (n.endsWith('.webp')) return 'image/webp';
    if (n.endsWith('.gif')) return 'image/gif';
    return 'image/jpeg';
  }

  Future<void> _pickImage() async {
    try {
      final x = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        imageQuality: 85,
      );
      if (x == null) return;
      final bytes = await x.readAsBytes();
      if (!mounted) return;
      setState(() {
        _imageBytes = bytes;
        _imageMime = _mimeOf(x);
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذّر اختيار الصورة')),
        );
      }
    }
  }

  Future<void> _mention() async {
    final user = await showModalBottomSheet<AppUser>(
      useRootNavigator: true,
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _MentionPicker(),
    );
    if (user == null) return;
    final insert = '@${user.handle} ';
    final value = _controller.value;
    final sel = value.selection;
    final start = sel.isValid ? sel.start : value.text.length;
    final end = sel.isValid ? sel.end : value.text.length;
    final text = value.text.replaceRange(start, end, insert);
    if (text.length > _maxLength) return;
    _controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: start + insert.length),
    );
  }

  Future<void> _publish() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _publishing) return;

    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _publishing = true);

    try {
      String? url;
      final bytes = _imageBytes;
      if (bytes != null) {
        url = await ref
            .read(socialRepositoryProvider)
            .uploadPostImage(bytes, _imageMime);
      }
      await ref
          .read(feedProvider.notifier)
          .addPost(text,
              visibility: _visibility, imageUrl: url, imageRatio: _ratio);
      navigator.pop();
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('تم نشر منشورك')));
    } catch (_) {
      if (mounted) setState(() => _publishing = false);
      messenger.showSnackBar(const SnackBar(content: Text('تعذّر نشر المنشور')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(currentUserProvider);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 16 + bottomInset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              UserAvatar(user: me, radius: 20),
              const SizedBox(width: 10),
              Text(me.name,
                  style: context.textStyles.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w800)),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            autofocus: true,
            minLines: 4,
            maxLines: 8,
            maxLength: _maxLength,
            decoration: const InputDecoration(hintText: 'شارك مرامك مع من حولك…'),
          ),
          if (_imageBytes != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: imageAspect(_ratio) == null
                        ? Image.memory(
                            _imageBytes!,
                            width: double.infinity,
                            height: 200,
                            fit: BoxFit.contain,
                          )
                        : AspectRatio(
                            aspectRatio: imageAspect(_ratio)!,
                            child: Image.memory(
                              _imageBytes!,
                              width: double.infinity,
                              fit: BoxFit.cover,
                            ),
                          ),
                  ),
                  PositionedDirectional(
                    top: 6,
                    end: 6,
                    child: CircleAvatar(
                      radius: 16,
                      backgroundColor: Colors.black54,
                      child: IconButton(
                        padding: EdgeInsets.zero,
                        iconSize: 18,
                        color: Colors.white,
                        icon: const AppIcon(Icons.close_rounded),
                        onPressed: () => setState(() => _imageBytes = null),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (_imageBytes != null) ...[
            Text('حجم الصورة في المنشور',
                style: context.textStyles.labelLarge
                    ?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: [
                for (final e in kImageRatios.entries)
                  ChoiceChip(
                    label: Text(e.value),
                    selected: _ratio == e.key,
                    onSelected: _publishing
                        ? null
                        : (_) => setState(() => _ratio = e.key),
                  ),
              ],
            ),
            const SizedBox(height: 10),
          ],
          Wrap(
            spacing: 8,
            children: [
              ActionChip(
                avatar: const AppIcon(Icons.image_outlined, size: 18),
                label: Text(_imageBytes == null ? 'إضافة صورة' : 'تغيير الصورة'),
                onPressed: _publishing ? null : _pickImage,
              ),
              ActionChip(
                avatar: const AppIcon(Icons.alternate_email_rounded, size: 18),
                label: const Text('ذكر'),
                onPressed: _publishing ? null : _mention,
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text('من يستطيع رؤية المنشور؟',
              style: context.textStyles.labelLarge
                  ?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          SegmentedButton<String>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(
                value: 'public',
                icon: AppIcon(Icons.public_rounded),
                label: Text('للجميع'),
              ),
              ButtonSegment(
                value: 'friends',
                icon: AppIcon(Icons.group_rounded),
                label: Text('الأصدقاء'),
              ),
            ],
            selected: {_visibility},
            onSelectionChanged: (v) => setState(() => _visibility = v.first),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: ValueListenableBuilder<TextEditingValue>(
              valueListenable: _controller,
              builder: (context, value, _) {
                final canPublish =
                    value.text.trim().isNotEmpty && !_publishing;
                return FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(120, 48),
                  ),
                  onPressed: canPublish ? _publish : null,
                  child: _publishing
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('انشر'),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// اختيار شخص للذكر: البحث باليوزر (handle) فقط.
class _MentionPicker extends ConsumerStatefulWidget {
  const _MentionPicker();

  @override
  ConsumerState<_MentionPicker> createState() => _MentionPickerState();
}

class _MentionPickerState extends ConsumerState<_MentionPicker> {
  List<AppUser> _results = const [];
  int _seq = 0;

  @override
  void initState() {
    super.initState();
    _search('');
  }

  Future<void> _search(String q) async {
    final seq = ++_seq;
    try {
      final r = await ref.read(socialRepositoryProvider).searchUsers(q);
      if (mounted && seq == _seq) setState(() => _results = r);
    } catch (_) {
      if (mounted && seq == _seq) setState(() => _results = const []);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.55,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TextField(
                autofocus: true,
                textDirection: TextDirection.ltr,
                onChanged: _search,
                decoration: const InputDecoration(
                  hintText: 'ابحث باليوزر',
                  prefixIcon: AppIcon(Icons.alternate_email_rounded),
                ),
              ),
            ),
            Expanded(
              child: _results.isEmpty
                  ? Center(
                      child: Text('لا نتائج',
                          style: TextStyle(color: context.muted)),
                    )
                  : ListView(
                      children: [
                        for (final u in _results)
                          ListTile(
                            leading: UserAvatar(user: u, radius: 20),
                            title: Text('@${u.handle}',
                                textDirection: TextDirection.ltr,
                                textAlign: TextAlign.start,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800)),
                            subtitle: Text(u.name),
                            onTap: () => Navigator.pop(context, u),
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
