import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../app_studio.dart';
import '../../../../core/icons/app_icons.dart';
import '../../../../core/widgets/image_editor.dart';
import '../../../../core/widgets/user_avatar.dart';
import '../../../../data/providers.dart';
import 'story_privacy_sheet.dart';
import 'story_style.dart';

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
  static const int _maxLength = 200;
  static const double _appBarH = 60;
  static const double _sliderH = 48;
  static const double _toolsW = 72;

  final _text = TextEditingController();
  final _focus = FocusNode();
  final _boxKey = GlobalKey();

  bool _busy = false;
  Uint8List? _image;
  String _mime = 'image/jpeg';

  Color _bg = storyBackgrounds.first;

  /// موضع النص (محاذاة -1..1) وحجمه (معامل). يتحكم بهما المستخدم يدوياً.
  double _ax = 0;
  double _ay = 0;
  double _scale = 1;
  double _startScale = 1;
  bool _posTouched = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _toast(String msg) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  void _setImage(Uint8List? bytes) {
    setState(() {
      _image = bytes;
      if (bytes != null) {
        _mime = 'image/png';
        if (!_posTouched) {
          _ax = 0;
          _ay = 0.8; // التعليق أسفل الصورة افتراضياً
        }
      } else if (!_posTouched) {
        _ax = 0;
        _ay = 0;
      }
    });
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
      _setImage(edited);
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
    _setImage(edited);
  }

  Future<void> _pickBackground() async {
    _focus.unfocus();
    final picked = await showModalBottomSheet<Color>(
      context: context,
      useRootNavigator: true,
      backgroundColor: Colors.white,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: Wrap(
            spacing: 16,
            runSpacing: 16,
            alignment: WrapAlignment.center,
            children: [
              for (final c in storyBackgrounds)
                GestureDetector(
                  onTap: () => Navigator.pop(ctx, c),
                  child: Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: c,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: c == _bg ? Colors.black : Colors.black26,
                        width: c == _bg ? 3 : 1,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    if (picked != null && mounted) setState(() => _bg = picked);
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
      final hasText = _text.text.trim().isNotEmpty;
      await repo.addStory(
        _text.text.trim(),
        imageUrl: url,
        textDx: hasText ? _ax : null,
        textDy: hasText ? _ay : null,
        textScale: hasText ? _scale : null,
        // ignore: deprecated_member_use
        bgColor: _bg.value,
      );
      ref.invalidate(storiesProvider);
      navigator.pop();
      messenger.showSnackBar(const SnackBar(content: Text('تمت إضافة قصتك')));
    } catch (_) {
      if (mounted) setState(() => _busy = false);
      messenger.showSnackBar(const SnackBar(
          content: Text('تعذّر نشر القصة. تأكد من تشغيل update14.sql')));
    }
  }

  // ── تحكم يدوي بالنص: سحب = موضع، قرص بإصبعين = حجم ──
  void _onScaleStart(ScaleStartDetails d) => _startScale = _scale;

  void _onScaleUpdate(ScaleUpdateDetails d, Size canvas) {
    final box = _boxKey.currentContext?.size ?? const Size(80, 40);
    final freeW = math.max(canvas.width - box.width, 40.0);
    final freeH = math.max(canvas.height - box.height, 40.0);
    setState(() {
      _posTouched = true;
      if (d.pointerCount >= 2) {
        _scale = (_startScale * d.scale).clamp(0.5, 3.0);
      }
      _ax = (_ax + 2 * d.focalPointDelta.dx / freeW).clamp(-1.0, 1.0);
      _ay = (_ay + 2 * d.focalPointDelta.dy / freeH).clamp(-1.0, 1.0);
    });
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(currentUserProvider);
    final screen = MediaQuery.sizeOf(context);
    final pad = MediaQuery.paddingOf(context);

    // حجم اللوحة ثابت (لا يتأثر بالكيبورد) بنسبة 9:16 كشاشة العرض
    final fullH = screen.height - pad.top - _appBarH - pad.bottom - _sliderH - 24;
    final areaW = screen.width - _toolsW - 16;
    final canvasW = math.max(120.0, math.min(areaW, fullH * 9 / 16));
    final canvasH = canvasW * 16 / 9;

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        toolbarHeight: _appBarH,
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        foregroundColor: Colors.black,
        elevation: 0,
        automaticallyImplyLeading: false,
        titleSpacing: 0,
        title: Row(
          children: [
            IconButton(
              icon: const AppIcon(Icons.close_rounded, color: Colors.black),
              onPressed: _busy ? null : () => Navigator.of(context).pop(),
            ),
            UserAvatar(user: me, radius: 16),
            const SizedBox(width: 8),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('قصة جديدة',
                        style: TextStyle(
                            color: Colors.black,
                            fontSize: 17,
                            fontWeight: FontWeight.w800)),
                    const SizedBox(width: 10),
                    _privacyPill(),
                  ],
                ),
              ),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 12),
            child: FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size(72, 40),
                backgroundColor: Colors.black,
                foregroundColor: Colors.white,
                disabledBackgroundColor: Colors.black12,
                disabledForegroundColor: Colors.black38,
              ),
              onPressed: _canPublish ? _publish : null,
              child: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Text('نشر'),
            ),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: SingleChildScrollView(
                // التمرير يدوياً معطّل كي لا يتعارض مع سحب النص؛ والكيبورد
                // يُظهر حقل الكتابة تلقائياً.
                physics: const NeverScrollableScrollPhysics(),
                padding: const EdgeInsets.only(top: 8, bottom: 8),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _canvas(canvasW, canvasH, screen.width),
                      SizedBox(height: _sliderH, child: _sizeSlider()),
                    ],
                  ),
                ),
              ),
            ),
            // الأدوات عمودياً أسفل زر النشر
            SizedBox(
              width: _toolsW,
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(top: 8, bottom: 16),
                child: _tools(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _privacyPill() => InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: _busy ? null : () => showStoryPrivacySheet(context),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.black38),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppIcon(Icons.lock_outline_rounded, size: 20, color: Colors.black),
              SizedBox(width: 5),
              Text('الخصوصية',
                  style: TextStyle(
                      color: Colors.black,
                      fontSize: 13,
                      fontWeight: FontWeight.w700)),
            ],
          ),
        ),
      );

  Widget _tools() {
    Widget tool(IconData icon, String label, VoidCallback onTap) => Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: _busy ? null : onTap,
            child: SizedBox(
              width: _toolsW - 8,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: const BoxDecoration(
                        color: Color(0xFFF1F1F1), shape: BoxShape.circle),
                    child: AppIcon(icon, size: 20, color: Colors.black),
                  ),
                  const SizedBox(height: 4),
                  Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          color: Colors.black,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600)),
                ],
              ),
            ),
          ),
        );

    return Column(
      children: [
        tool(Icons.text_fields_rounded, 'نص', _focus.requestFocus),
        tool(Icons.palette_outlined, 'الخلفية', _pickBackground),
        if (_image == null)
          tool(Icons.add_photo_alternate_outlined, 'إضافة صورة', _pickImage)
        else ...[
          tool(Icons.tune_rounded, 'تعديل', _editImage),
          tool(Icons.swap_horiz_rounded, 'استبدال', _pickImage),
          tool(Icons.delete_outline_rounded, 'حذف', () => _setImage(null)),
        ],
      ],
    );
  }

  Widget _sizeSlider() {
    final show = _text.text.isNotEmpty;
    if (!show) return const SizedBox.shrink();
    return Row(
      children: [
        const SizedBox(width: 10),
        const Text('أ', style: TextStyle(fontSize: 12, color: Colors.black54)),
        Expanded(
          child: Slider(
            value: _scale,
            min: 0.5,
            max: 3,
            activeColor: Colors.black,
            inactiveColor: Colors.black12,
            onChanged: (v) => setState(() => _scale = v),
          ),
        ),
        const Text('أ', style: TextStyle(fontSize: 22, color: Colors.black54)),
        const SizedBox(width: 10),
      ],
    );
  }

  Widget _canvas(double w, double h, double screenW) {
    final cfg = AppStudio.config.value;
    // ignore: deprecated_member_use
    final fg = storyForeground(_bg.value);
    final s = w / screenW; // نسبة اللوحة إلى شاشة العرض
    final base = cfg.dbl(_image != null ? 'storyTextSizeImg' : 'storyTextSize');
    final fontPx = base * _scale * storyFontFactor(screenW) * s;
    final canvas = Size(w, h);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      // قبل وضع الصورة: الضغط في أي مكان يفتح الكيبورد
      onTap: _image == null ? _focus.requestFocus : null,
      child: Container(
        width: w,
        height: h,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: _bg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.black12),
        ),
        child: Stack(
          children: [
            if (_image != null)
              Positioned.fill(
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 32 * s),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(20 * s),
                      child: Image.memory(_image!,
                          fit: BoxFit.contain, width: double.infinity),
                    ),
                  ),
                ),
              ),
            Positioned.fill(
              child: Align(
                alignment: Alignment(_ax, _ay),
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onScaleStart: _onScaleStart,
                  onScaleUpdate: (d) => _onScaleUpdate(d, canvas),
                  child: Container(
                    key: _boxKey,
                    constraints: BoxConstraints(
                      minWidth: 56,
                      minHeight: 48,
                      maxWidth: w - 64 * s,
                    ),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        // الأيقونة بدل العبارات التوضيحية
                        if (_text.text.isEmpty)
                          IgnorePointer(
                            child: AppIcon(Icons.text_fields_rounded,
                                size: 30, color: fg.withAlpha(90)),
                          ),
                        IntrinsicWidth(
                          child: TextField(
                            controller: _text,
                            focusNode: _focus,
                            onChanged: (_) => setState(() {}),
                            textAlign: TextAlign.center,
                            minLines: 1,
                            maxLines: null,
                            maxLength: _maxLength,
                            // لا عدّاد دائم؛ يُعرض بالأسفل أثناء الكتابة فقط
                            buildCounter: (_,
                                    {required currentLength,
                                    required isFocused,
                                    required maxLength}) =>
                                null,
                            scrollPhysics: const NeverScrollableScrollPhysics(),
                            cursorColor: fg,
                            style: TextStyle(
                              color: fg,
                              fontSize: fontPx,
                              fontWeight: FontWeight.w800,
                              height: 1.5,
                            ),
                            decoration: const InputDecoration(
                              isDense: true,
                              filled: false,
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              contentPadding: EdgeInsets.symmetric(
                                  horizontal: 4, vertical: 8),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            // حد الأحرف: يظهر أثناء الكتابة فقط
            if (_focus.hasFocus)
              PositionedDirectional(
                bottom: 10,
                end: 14,
                child: Text(
                  '${_text.text.characters.length}/$_maxLength',
                  style: TextStyle(color: fg.withAlpha(150), fontSize: 11),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
