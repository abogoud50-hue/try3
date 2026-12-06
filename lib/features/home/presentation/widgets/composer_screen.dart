import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../app_studio.dart';
import '../../../../core/icons/app_icons.dart';
import '../../../../core/theme/theme_x.dart';
import '../../../../core/utils/arabic_numbers.dart';
import '../../../../core/widgets/image_editor.dart';
import '../../../../core/widgets/post_content.dart';
import '../../../../core/widgets/user_avatar.dart';
import '../../../../data/models/app_user.dart';
import '../../../../data/providers.dart';
import '../../application/feed_notifier.dart';

/// يفتح صفحة إنشاء المنشور بكامل الشاشة.
Future<void> openComposer(BuildContext context) {
  return Navigator.of(context, rootNavigator: true).push<void>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => const ComposerScreen(),
    ),
  );
}

class ComposerScreen extends ConsumerStatefulWidget {
  const ComposerScreen({super.key});

  @override
  ConsumerState<ComposerScreen> createState() => _ComposerScreenState();
}

class _ComposerScreenState extends ConsumerState<ComposerScreen> {
  static const int _maxLength = 280;
  final _controller = TextEditingController();
  bool _publishing = false;
  String _visibility = 'public';
  Uint8List? _imageBytes;
  String _imageMime = 'image/jpeg';
  String _ratio = 'auto';

  bool get _dirty =>
      _controller.text.trim().isNotEmpty || _imageBytes != null;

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
      final edited = await openImageEditor(context, bytes,
          allowRatio: false,
          initialBackground: AppStudio.config.value.uiColor('editorBg'),
          initialBlurBackground:
              AppStudio.config.value.flag('editorBlurBgDefault'),
          title: 'تعديل صورة المنشور');
      if (!mounted || edited == null) return;
      setState(() {
        _imageBytes = edited;
        _imageMime = 'image/png';
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذّر اختيار الصورة')),
        );
      }
    }
  }

  Future<void> _editImage() async {
    final cur = _imageBytes;
    if (cur == null) return;
    final edited = await openImageEditor(context, cur,
        allowRatio: false, title: 'تعديل صورة المنشور');
    if (!mounted || edited == null) return;
    setState(() {
      _imageBytes = edited;
      _imageMime = 'image/png';
    });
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

  Future<void> _confirmDiscard() async {
    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تجاهل المنشور؟'),
        content: const Text('لن يُحفظ ما كتبته.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('متابعة الكتابة')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('تجاهل')),
        ],
      ),
    );
    if (discard == true && mounted) Navigator.of(context).pop();
  }

  final GlobalKey _chipKey = GlobalKey();

  static const _visOptions = <String, (IconData, String)>{
    'public': (Icons.public_rounded, 'للجميع'),
    'friends': (Icons.group_rounded, 'الأصدقاء'),
  };

  /// شريحة الخصوصية بشكلها الواحد (تُستخدم في الشريط وفي القائمة الممتدة).
  Widget _chipFace(BuildContext context, String key,
      {bool selected = false, bool arrow = false}) {
    final (icon, label) = _visOptions[key]!;
    final c = context.colors.primary;
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 4, 6, 4),
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: c.withAlpha(selected ? 220 : 120)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppIcon(icon, size: 15, color: c),
          const SizedBox(width: 5),
          Text(label,
              style: context.textStyles.labelMedium
                  ?.copyWith(color: c, fontWeight: FontWeight.w700)),
          if (arrow)
            AppIcon(Icons.arrow_drop_down_rounded, size: 20, color: c)
          else
            const SizedBox(width: 14),
        ],
      ),
    );
  }

  /// عند الضغط: تمتد الشريحة نفسها للأسفل بخيارات من نفس الشكل،
  /// وتصبح الخلفية ضبابية.
  Future<void> _openVisibilityMenu() async {
    final box = _chipKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    final topLeft = box.localToGlobal(Offset.zero);
    final rect = topLeft & box.size;

    final picked = await showGeneralDialog<String>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'إغلاق',
      barrierColor: Colors.black.withAlpha(40),
      transitionDuration: const Duration(milliseconds: 180),
      pageBuilder: (ctx, _, __) {
        final keys = [
          _visibility,
          ..._visOptions.keys.where((k) => k != _visibility),
        ];
        return Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => Navigator.of(ctx).pop(),
                child: BackdropFilter(
                  filter: ui.ImageFilter.blur(
                    sigmaX: AppStudio.config.value.dbl('privacyBlur'),
                    sigmaY: AppStudio.config.value.dbl('privacyBlur'),
                  ),
                  child: const SizedBox.expand(),
                ),
              ),
            ),
            Positioned(
              left: rect.left,
              top: rect.top,
              child: Material(
                type: MaterialType.transparency,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var i = 0; i < keys.length; i++)
                      Padding(
                        padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
                        child: GestureDetector(
                          onTap: () => Navigator.of(ctx).pop(keys[i]),
                          child: _chipFace(ctx, keys[i],
                              selected: i == 0, arrow: i == 0),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
      transitionBuilder: (_, anim, __, child) => FadeTransition(
        opacity: CurvedAnimation(parent: anim, curve: Curves.easeOut),
        child: ScaleTransition(
          alignment: Alignment.topLeft,
          scale: Tween(begin: 0.96, end: 1.0).animate(
              CurvedAnimation(parent: anim, curve: Curves.easeOutCubic)),
          child: child,
        ),
      ),
    );
    if (picked != null && mounted) setState(() => _visibility = picked);
  }

  Widget _visibilityChip(BuildContext context) {
    return GestureDetector(
      key: _chipKey,
      onTap: _publishing ? null : _openVisibilityMenu,
      child: _chipFace(context, _visibility, arrow: true),
    );
  }

  Widget _imagePreview(BuildContext context) {
    final bytes = _imageBytes!;
    final aspect = imageAspect(_ratio);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Stack(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: aspect == null
                  ? Image.memory(bytes,
                      width: double.infinity, height: 240, fit: BoxFit.contain)
                  : AspectRatio(
                      aspectRatio: aspect,
                      child: Image.memory(bytes,
                          width: double.infinity, fit: BoxFit.cover),
                    ),
            ),
            PositionedDirectional(
              top: 8,
              start: 8,
              child: CircleAvatar(
                radius: 16,
                backgroundColor: Colors.black54,
                child: IconButton(
                  padding: EdgeInsets.zero,
                  iconSize: 18,
                  color: Colors.white,
                  tooltip: 'تعديل الصورة',
                  icon: const AppIcon(Icons.tune_rounded),
                  onPressed: _publishing ? null : _editImage,
                ),
              ),
            ),
            PositionedDirectional(
              top: 8,
              end: 8,
              child: CircleAvatar(
                radius: 16,
                backgroundColor: Colors.black54,
                child: IconButton(
                  padding: EdgeInsets.zero,
                  iconSize: 18,
                  color: Colors.white,
                  icon: const AppIcon(Icons.close_rounded),
                  onPressed: _publishing
                      ? null
                      : () => setState(() => _imageBytes = null),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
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
                onSelected:
                    _publishing ? null : (_) => setState(() => _ratio = e.key),
              ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(currentUserProvider);

    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: _controller,
      builder: (context, value, _) {
        final len = value.text.length;
        final left = _maxLength - len;
        final canPublish = value.text.trim().isNotEmpty && !_publishing;

        return PopScope(
          canPop: !_dirty || _publishing,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _confirmDiscard();
          },
          child: Scaffold(
            appBar: AppBar(
              centerTitle: true,
              leading: IconButton(
                tooltip: 'إغلاق',
                icon: const AppIcon(Icons.close_rounded),
                onPressed: _publishing ? null : () => Navigator.maybePop(context),
              ),
              title: const Text('منشور جديد'),
              actions: [
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 12),
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(76, 38),
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                    ),
                    onPressed: canPublish ? _publish : null,
                    child: _publishing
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
            body: SafeArea(
              top: false,
              child: Column(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              UserAvatar(user: me, radius: 22),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(me.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: context.textStyles.titleSmall
                                            ?.copyWith(
                                                fontWeight: FontWeight.w800)),
                                    const SizedBox(height: 4),
                                    Align(
                                      alignment:
                                          AlignmentDirectional.centerStart,
                                      child: _visibilityChip(context),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          TextField(
                            controller: _controller,
                            autofocus: true,
                            enabled: !_publishing,
                            minLines: 5,
                            maxLines: null,
                            maxLength: _maxLength,
                            keyboardType: TextInputType.multiline,
                            textInputAction: TextInputAction.newline,
                            buildCounter: (_,
                                    {required currentLength,
                                    required isFocused,
                                    required maxLength}) =>
                                null,
                            style: context.textStyles.bodyLarge
                                ?.copyWith(fontSize: 18, height: 1.6),
                            decoration: InputDecoration(
                              hintText: 'شارك ما تفكر به مع الآخرين',
                              hintStyle: TextStyle(
                                  color: context.muted, fontSize: 18),
                              filled: false,
                              isDense: true,
                              contentPadding: EdgeInsets.zero,
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              disabledBorder: InputBorder.none,
                              errorBorder: InputBorder.none,
                              focusedErrorBorder: InputBorder.none,
                            ),
                          ),
                          if (_imageBytes != null) ...[
                            const SizedBox(height: 16),
                            _imagePreview(context),
                          ],
                        ],
                      ),
                    ),
                  ),
                  Divider(height: 1, color: context.hairline),
                  Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(8, 4, 16, 4),
                    child: Row(
                      children: [
                        IconButton(
                          tooltip:
                              _imageBytes == null ? 'إضافة صورة' : 'تغيير الصورة',
                          onPressed: _publishing ? null : _pickImage,
                          icon: AppIcon(Icons.image_outlined,
                              color: context.colors.primary),
                        ),
                        IconButton(
                          tooltip: 'ذكر شخص',
                          onPressed: _publishing ? null : _mention,
                          icon: AppIcon(Icons.alternate_email_rounded,
                              color: context.colors.primary),
                        ),
                        const Spacer(),
                        Text(
                          toArabicDigits(left),
                          style: context.textStyles.labelLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: left <= 20
                                ? context.colors.error
                                : context.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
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
