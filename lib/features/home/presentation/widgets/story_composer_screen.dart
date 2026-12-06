import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../app_studio.dart';
import '../../../../core/icons/app_icons.dart';
import '../../../../core/widgets/image_editor.dart';
import '../../../../data/providers.dart';
import 'story_privacy_sheet.dart';

/// صفحة كاملة لإضافة قصة: نص و/أو صورة.
Future<void> showStoryComposer(BuildContext context) {
  return Navigator.of(context, rootNavigator: true).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => const StoryComposerScreen(),
    ),
  );
}

class StoryComposerScreen extends ConsumerStatefulWidget {
  const StoryComposerScreen({super.key});

  @override
  ConsumerState<StoryComposerScreen> createState() =>
      _StoryComposerScreenState();
}

class _StoryComposerScreenState extends ConsumerState<StoryComposerScreen> {
  final _text = TextEditingController();
  bool _busy = false;
  Uint8List? _image;
  String _mime = 'image/jpeg';

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _toast(String msg) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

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
      final edited = await openImageEditor(
        context,
        bytes,
        initialRatio: AppStudio.config.value.str('editorStoryFrame'),
        initialBackground: AppStudio.config.value.uiColor('editorBg'),
        initialBlurBackground:
            AppStudio.config.value.flag('editorBlurBgDefault'),
        title: 'تعديل صورة القصة',
      );
      if (!mounted || edited == null) return;
      setState(() {
        _image = edited;
        _mime = 'image/png';
      });
    } catch (_) {
      _toast('تعذّر اختيار الصورة');
    }
  }

  /// إعادة فتح المحرر على الصورة الحالية (قص، تكبير، خلفية…).
  Future<void> _editImage() async {
    final cur = _image;
    if (cur == null) return;
    final edited = await openImageEditor(
      context,
      cur,
      initialRatio: 'original',
      title: 'تعديل صورة القصة',
    );
    if (!mounted || edited == null) return;
    setState(() {
      _image = edited;
      _mime = 'image/png';
    });
  }

  bool get _canPublish =>
      !_busy && (_image != null || _text.text.trim().isNotEmpty);

  Future<void> _publish() async {
    if (!_canPublish) return;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final repo = ref.read(socialRepositoryProvider);
      String? url;
      if (_image != null) {
        url = await repo.uploadPostImage(_image!, _mime);
      }
      await repo.addStory(_text.text.trim(), imageUrl: url);
      ref.invalidate(storiesProvider);
      navigator.pop();
      messenger.showSnackBar(const SnackBar(content: Text('تمت إضافة قصتك')));
    } catch (_) {
      if (mounted) setState(() => _busy = false);
      messenger.showSnackBar(const SnackBar(
          content: Text('تعذّر نشر القصة. تأكد من تشغيل update11.sql')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(currentUserProvider);
    final base = Color(me.colorValue);

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        leading: IconButton(
          icon: const AppIcon(Icons.close_rounded, color: Colors.white),
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
        ),
        title: const Text('قصة جديدة',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
        actions: [
          IconButton(
            tooltip: 'خصوصية القصص',
            icon: const AppIcon(Icons.lock_outline_rounded, color: Colors.white),
            onPressed: _busy ? null : () => showStoryPrivacySheet(context),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 12),
            child: FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size(84, 40),
                backgroundColor: Colors.white,
                foregroundColor: Colors.black87,
                disabledBackgroundColor: Colors.white24,
                disabledForegroundColor: Colors.white54,
              ),
              onPressed: _canPublish ? _publish : null,
              child: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('نشر'),
            ),
          ),
        ],
      ),
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [base, Colors.black87],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: _image == null
                    ? Padding(
                        padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
                        child: Center(child: _field(28, 8)),
                      )
                    : Padding(
                        padding: const EdgeInsets.fromLTRB(16, 56, 16, 8),
                        child: Column(
                          children: [
                            Expanded(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(20),
                                child: Image.memory(_image!,
                                    fit: BoxFit.contain,
                                    width: double.infinity),
                              ),
                            ),
                            const SizedBox(height: 8),
                            _field(18, 2),
                          ],
                        ),
                      ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    TextButton.icon(
                      style:
                          TextButton.styleFrom(foregroundColor: Colors.white),
                      onPressed: _busy ? null : _pickImage,
                      icon: const AppIcon(Icons.image_outlined,
                          color: Colors.white),
                      label: Text(_image == null ? 'إضافة صورة' : 'تغيير الصورة'),
                    ),
                    if (_image != null)
                      TextButton.icon(
                        style:
                            TextButton.styleFrom(foregroundColor: Colors.white),
                        onPressed: _busy ? null : _editImage,
                        icon: const AppIcon(Icons.tune_rounded,
                            color: Colors.white),
                        label: const Text('تعديل'),
                      ),
                    if (_image != null)
                      TextButton.icon(
                        style:
                            TextButton.styleFrom(foregroundColor: Colors.white),
                        onPressed:
                            _busy ? null : () => setState(() => _image = null),
                        icon: const AppIcon(Icons.delete_outline_rounded,
                            color: Colors.white),
                        label: const Text('إزالة'),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _field(double size, int maxLines) => TextField(
        controller: _text,
        autofocus: _image == null,
        onChanged: (_) => setState(() {}),
        textAlign: TextAlign.center,
        minLines: 1,
        maxLines: maxLines,
        maxLength: 200,
        cursorColor: Colors.white,
        style: TextStyle(
          color: Colors.white,
          fontSize: size,
          fontWeight: FontWeight.w800,
          height: 1.5,
        ),
        decoration: InputDecoration(
          filled: false,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          hintText: _image == null ? 'اكتب قصتك… تظهر 24 ساعة' : 'أضف تعليقاً (اختياري)',
          hintStyle: TextStyle(color: Colors.white54, fontSize: size - 2),
          counterStyle: const TextStyle(color: Colors.white70),
        ),
      );
}
