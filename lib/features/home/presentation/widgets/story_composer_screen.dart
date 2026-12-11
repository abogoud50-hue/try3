import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../app_studio.dart';
import '../../../../core/icons/app_icons.dart';
import '../../../../core/theme/app_fonts.dart';
import '../../../../core/theme/theme_x.dart';
import '../../../../core/widgets/story_image_editor.dart';
import '../../../../core/widgets/user_avatar.dart';
import '../../../../data/providers.dart';
import '../../../../core/widgets/story_ui.dart';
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

enum _Layer { none, text, image }

class StoryComposerScreen extends ConsumerStatefulWidget {
  const StoryComposerScreen({super.key});

  @override
  ConsumerState<StoryComposerScreen> createState() =>
      _StoryComposerScreenState();
}

class _StoryComposerScreenState extends ConsumerState<StoryComposerScreen> {
  static const int _maxLength = 200;
  static const double _appBarH = 60;
  static const double _toolsW = 64;

  final _text = TextEditingController();
  final _focus = FocusNode();
  final _boxKey = GlobalKey();

  bool _busy = false;
  Uint8List? _image;
  Uint8List? _orig; // الأصل قبل القص لإعادة القص
  String _mime = 'image/jpeg';

  /// ضبط الصورة يدوياً: إزاحة (بكسل منطقي من المركز) ومعامل تكبير.
  Offset _imgOff = Offset.zero;
  double _imgScale = 1;
  double _startImgScale = 1;

  /// الطبقة المستهدفة في اللمسة الحالية: النص فوق الصورة دائماً.
  _Layer _layer = _Layer.none;
  static const double _hitPad = 34;

  bool _blur = false;

  /// خط النص ثابت (الافتراضي)؛ اللون null = تلقائي حسب الخلفية.
  static const String _font = AppFonts.plexKey;
  Color? _textColor;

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

  void _setImage(Uint8List? bytes, {Uint8List? original}) {
    setState(() {
      _image = bytes;
      _orig = bytes == null ? null : (original ?? _orig);
      _imgOff = Offset.zero;
      _imgScale = 1;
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
      final edited = await openStoryImageEditor(
        context,
        bytes,
        initialRatio: AppStudio.config.value.str('editorStoryFrame'),
      );
      if (!mounted || edited == null) return;
      _setImage(edited, original: bytes);
    } catch (_) {
      _toast('تعذّر اختيار الصورة');
    }
  }

  Future<void> _editImage() async {
    final src = _orig ?? _image;
    if (src == null) return;
    _focus.unfocus();
    final edited = await openStoryImageEditor(context, src,
        initialRatio: AppStudio.config.value.str('editorStoryFrame'));
    if (!mounted || edited == null) return;
    _setImage(edited, original: src);
  }

  Future<Color?> _colorSheet(List<Color> colors, Color? current,
      {bool withAuto = false}) {
    _focus.unfocus();
    return showStorySheet<Color>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: Wrap(
            spacing: 16,
            runSpacing: 16,
            alignment: WrapAlignment.center,
            children: [
              if (withAuto)
                GestureDetector(
                  onTap: () => Navigator.pop(ctx, Colors.transparent),
                  child: Container(
                    width: 46,
                    height: 46,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                          color: ctx.colors.onSurface
                              .withAlpha(current == null ? 255 : 70),
                          width: current == null ? 3 : 1),
                    ),
                    child: const Text('تلقائي',
                        style: TextStyle(
                            fontSize: 10, fontWeight: FontWeight.w700)),
                  ),
                ),
              for (final c in colors)
                GestureDetector(
                  onTap: () => Navigator.pop(ctx, c),
                  child: Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: c,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: ctx.colors.onSurface
                            .withAlpha(c == current ? 255 : 70),
                        width: c == current ? 3 : 1,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  static const _textColors = <Color>[
    Color(0xFFFFFFFF),
    Color(0xFF000000),
    Color(0xFFEAB308),
    Color(0xFFEF4444),
    Color(0xFF22C55E),
    Color(0xFF3B82F6),
    Color(0xFFEC4899),
    Color(0xFFF97316),
  ];

  Future<void> _pickTextColor() async {
    final c = await _colorSheet(_textColors, _textColor, withAuto: true);
    if (c == null || !mounted) return;
    setState(() => _textColor = c == Colors.transparent ? null : c);
  }

  bool get _canPublish =>
      !_busy && (_image != null || _text.text.trim().isNotEmpty);

  Future<void> _publish() async {
    if (!_canPublish) return;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final container = ProviderScope.containerOf(context);
    setState(() => _busy = true);
    try {
      // التجهيز المحلي فقط (سريع)، ثم تُغلق الشاشة ويكمل الرفع في الخلفية.
      Uint8List? bytes;
      var mime = _mime;
      if (_image != null) {
        final identity = _imgOff == Offset.zero && _imgScale == 1;
        bytes =
            identity ? _image! : await _bakeImage(MediaQuery.sizeOf(context));
        mime = identity ? _mime : 'image/png';
      }
      final text = _text.text.trim();
      final hasText = text.isNotEmpty;
      final hasImage = _image != null;
      final ax = _ax, ay = _ay, scale = _scale, font = _font;
      final color = _textColor?.value;
      // ignore: deprecated_member_use
      final bg = _blur && hasImage ? storyBlurBg : null;

      container.read(pendingStoryProvider.notifier).state =
          PendingStory(image: bytes, text: text);
      navigator.pop();
      unawaited(_uploadStory(
        container,
        messenger,
        bytes: bytes,
        mime: mime,
        text: text,
        textDx: (hasText || hasImage) ? ax : null,
        textDy: (hasText || hasImage) ? ay : null,
        textScale: hasText ? scale : null,
        textFont: hasText ? font : null,
        textColor: hasText ? color : null,
        bgColor: bg,
      ));
    } catch (_) {
      if (mounted) setState(() => _busy = false);
      messenger.showSnackBar(const SnackBar(content: Text('تعذّر تجهيز القصة')));
    }
  }

  /// يدمج ضبط الصورة (إزاحة/تكبير) داخل صورة PNG بنفس منطقة العرض
  /// التي يستخدمها عارض القصص (العرض − 64 × ارتفاع الشاشة).
  Future<Uint8List> _bakeImage(Size screen) async {
    final codec = await ui.instantiateImageCodec(_image!);
    final img = (await codec.getNextFrame()).image;
    final aw = screen.width - 64, ah = screen.height;
    final k = (1080 / screen.width).clamp(1.0, 3.0).toDouble();
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec);
    canvas.scale(k);
    final fs = math.min(aw / img.width, ah / img.height);
    canvas.translate(aw / 2 + _imgOff.dx, ah / 2 + _imgOff.dy);
    canvas.scale(_imgScale);
    canvas.drawImageRect(
      img,
      Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
      Rect.fromCenter(
          center: Offset.zero, width: img.width * fs, height: img.height * fs),
      Paint()..filterQuality = FilterQuality.high,
    );
    final pic = rec.endRecording();
    final out = await pic.toImage((aw * k).round(), (ah * k).round());
    final data = await out.toByteData(format: ui.ImageByteFormat.png);
    img.dispose();
    out.dispose();
    pic.dispose();
    return data!.buffer.asUint8List();
  }

  // ── تحكم يدوي بطبقتين: النص فوق الصورة ──
  // اللمسة التي تبدأ على صندوق النص تحرّك النص/تكبّره، وما عداها
  // (فوق الصورة أو خارجها) يحرّك الصورة. قرص بإصبعين = تكبير.

  bool _hitsText(Offset global) {
    if (_text.text.isEmpty) return false;
    final ro = _boxKey.currentContext?.findRenderObject();
    if (ro is! RenderBox || !ro.attached) return false;
    final rect = (ro.localToGlobal(Offset.zero) & ro.size).inflate(_hitPad);
    return rect.contains(global);
  }

  void _onScaleStart(ScaleStartDetails d) {
    _startScale = _scale;
    _startImgScale = _imgScale;
    _layer = _hitsText(d.focalPoint)
        ? _Layer.text
        : (_image != null ? _Layer.image : _Layer.none);
  }

  void _onScaleUpdate(ScaleUpdateDetails d, Size canvas) {
    switch (_layer) {
      case _Layer.text:
        final box = _boxKey.currentContext?.size ?? const Size(80, 40);
        final freeW = math.max(canvas.width - box.width, 40.0);
        final freeH = math.max(canvas.height - box.height, 40.0);
        setState(() {
          _posTouched = true;
          if (d.pointerCount >= 2) {
            _scale = (_startScale * d.scale).clamp(0.5, 3.0).toDouble();
          }
          _ax = (_ax + 2 * d.focalPointDelta.dx / freeW).clamp(-1.0, 1.0);
          _ay = (_ay + 2 * d.focalPointDelta.dy / freeH).clamp(-1.0, 1.0);
        });
      case _Layer.image:
        final aw = canvas.width - 64;
        setState(() {
          if (d.pointerCount >= 2) {
            _imgScale = (_startImgScale * d.scale).clamp(0.3, 5.0).toDouble();
          }
          _imgOff = Offset(
            (_imgOff.dx + d.focalPointDelta.dx).clamp(-aw, aw).toDouble(),
            (_imgOff.dy + d.focalPointDelta.dy)
                .clamp(-canvas.height, canvas.height)
                .toDouble(),
          );
        });
      case _Layer.none:
        break;
    }
  }

  void _onTapUp(TapUpDetails d) {
    if (_hitsText(d.globalPosition) || !_focus.hasFocus) {
      _focus.requestFocus();
    } else {
      _focus.unfocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(currentUserProvider);
    final screen = MediaQuery.sizeOf(context);
    final pad = MediaQuery.paddingOf(context);
    final bannerBg = context.colors.surface;
    final bannerFg = context.colors.onSurface;
    final fg = bannerFg;
    final topInset = pad.top + _appBarH;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      extendBodyBehindAppBar: true,
      // البانر العلوي ثابت بلون الوضع (أبيض/داكن) ولا يتأثر بلون الخلفية
      appBar: AppBar(
        toolbarHeight: _appBarH,
        backgroundColor: bannerBg,
        surfaceTintColor: Colors.transparent,
        foregroundColor: bannerFg,
        elevation: 0,
        scrolledUnderElevation: 0,
        automaticallyImplyLeading: false,
        titleSpacing: 0,
        title: Row(
          children: [
            IconButton(
              icon: AppIcon(Icons.close_rounded, color: bannerFg),
              onPressed: _busy ? null : () => Navigator.of(context).pop(),
            ),
            UserAvatar(user: me, radius: 16),
            const SizedBox(width: 8),
            Text('قصة جديدة',
                style: TextStyle(
                    color: bannerFg,
                    fontSize: 17,
                    fontWeight: FontWeight.w800)),
            // الخصوصية في منتصف المسافة بين «قصة جديدة» و«نشر»
            Expanded(child: Center(child: _privacyPill(bannerFg))),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 12),
            child: FilledButton(
              style: storyFilledStyle(bg: bannerFg, fg: bannerBg),
              onPressed: _canPublish ? _publish : null,
              child: _busy
                  ? SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: bannerBg),
                    )
                  : const Text('نشر'),
            ),
          ),
        ],
      ),
      // التمرير اليدوي معطّل كي لا يتعارض مع سحب النص؛ والكيبورد
      // يُظهر حقل الكتابة تلقائياً.
      body: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        child: SizedBox(
          width: screen.width,
          height: screen.height,
          child: Stack(
            children: [
              // لوحة مفتوحة بكامل الصفحة (الصورة قد تكون أسفل الأيقونات)
              if (_blur && _image != null)
                Positioned.fill(
                    child: storyBlur(MemoryImage(_image!), Theme.of(context))),
              Positioned.fill(child: _canvas(screen, fg)),
              PositionedDirectional(
                end: 6,
                top: topInset + 8,
                bottom: pad.bottom + 8,
                width: _toolsW,
                child: SingleChildScrollView(child: _tools(fg)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _privacyPill(Color fg) => InkWell(
        borderRadius: BorderRadius.circular(dsM),
        onTap: _busy ? null : () => showStoryPrivacySheet(context),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(dsM),
            border: Border.all(color: fg.withAlpha(90)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppIcon(Icons.lock_outline_rounded, size: 17, color: fg),
              const SizedBox(width: 4),
              Text('الخصوصية',
                  style: TextStyle(
                      color: fg, fontSize: 12, fontWeight: FontWeight.w700)),
            ],
          ),
        ),
      );

  Widget _tools(Color fg) {
    Widget tool(IconData icon, String label, VoidCallback onTap) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: InkWell(
            borderRadius: storyButtonRadius,
            onTap: _busy ? null : onTap,
            child: SizedBox(
              width: _toolsW - 6,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                        color: fg.withAlpha(30), shape: BoxShape.circle),
                    child: AppIcon(icon, size: 19, color: fg),
                  ),
                  const SizedBox(height: 3),
                  Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          color: fg,
                          fontSize: 10,
                          fontWeight: FontWeight.w600)),
                ],
              ),
            ),
          ),
        );

    return Column(
      children: [
        tool(Icons.text_fields_rounded, 'نص', _focus.requestFocus),
        tool(Icons.format_color_text_rounded, 'لون النص', _pickTextColor),
        if (_image != null)
          tool(_blur ? Icons.blur_off_rounded : Icons.blur_on_rounded,
              'ضبابية', () => setState(() => _blur = !_blur)),
        if (_image == null)
          tool(Icons.add_photo_alternate_outlined, 'إضافة صورة', _pickImage)
        else ...[
          tool(Icons.crop_rounded, 'قص', _editImage),
          tool(Icons.swap_horiz_rounded, 'استبدال', _pickImage),
          tool(Icons.delete_outline_rounded, 'حذف', () => _setImage(null)),
        ],
        if (_text.text.isNotEmpty) _sizeSlider(fg),
      ],
    );
  }

  /// شريط حجم النص عمودي: الزائد في الأعلى والناقص في الأسفل.
  Widget _sizeSlider(Color fg) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppIcon(Icons.add_rounded, size: 20, color: fg),
          SizedBox(
            width: 34,
            height: 130,
            child: RotatedBox(
              quarterTurns: 3,
              child: Slider(
                value: _scale,
                min: 0.5,
                max: 3,
                activeColor: fg,
                inactiveColor: fg.withAlpha(50),
                onChanged: (v) => setState(() => _scale = v),
              ),
            ),
          ),
          AppIcon(Icons.remove_rounded, size: 20, color: fg),
        ],
      );

  Widget _canvas(Size screen, Color chromeFg) {
    final cfg = AppStudio.config.value;
    final w = screen.width;
    final textFg = _textColor ?? chromeFg;
    final base = cfg.dbl(_image != null ? 'storyTextSizeImg' : 'storyTextSize');
    final fontPx = base * _scale * storyFontFactor(w);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onScaleStart: _onScaleStart,
      onScaleUpdate: (d) => _onScaleUpdate(d, screen),
      onScaleEnd: (_) => _layer = _Layer.none,
      onTapUp: _onTapUp,
      child: Stack(
        children: [
          // الطبقة السفلى: الصورة (إزاحة + تكبير يدويان)
          if (_image != null)
            Positioned(
              left: 32,
              right: 32,
              top: 0,
              bottom: 0,
              child: IgnorePointer(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(dsL),
                  child: Transform.translate(
                    offset: _imgOff,
                    child: Transform.scale(
                      scale: _imgScale,
                      child: Center(
                        child: Image.memory(_image!,
                            fit: BoxFit.contain, width: double.infinity),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          // الطبقة العليا: النص (اللمس يُعالج في الكاشف الخارجي)
          Positioned.fill(
            child: IgnorePointer(
              child: Align(
                alignment: Alignment(_ax, _ay),
                child: Container(
                  key: _boxKey,
                  constraints: BoxConstraints(
                    minWidth: 56,
                    minHeight: 48,
                    maxWidth: w - 64,
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      if (_text.text.isEmpty)
                        AppIcon(Icons.text_fields_rounded,
                            size: 30, color: chromeFg.withAlpha(90)),
                      IntrinsicWidth(
                        child: TextField(
                          controller: _text,
                          focusNode: _focus,
                          onChanged: (_) => setState(() {}),
                          textAlign: TextAlign.center,
                          minLines: 1,
                          maxLines: null,
                          maxLength: _maxLength,
                          buildCounter: (_,
                                  {required currentLength,
                                  required isFocused,
                                  required maxLength}) =>
                              null,
                          scrollPhysics: const NeverScrollableScrollPhysics(),
                          cursorColor: textFg,
                          style: AppFonts.style(
                            _font,
                            TextStyle(
                              color: textFg,
                              fontSize: fontPx,
                              fontWeight: FontWeight.w800,
                              height: 1.5,
                            ),
                          ),
                          decoration: const InputDecoration(
                            isDense: true,
                            filled: false,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            contentPadding: EdgeInsets.symmetric(
                                horizontal: 12, vertical: 14),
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
              bottom: 12,
              start: 16,
              child: Text(
                '${_text.text.characters.length}/$_maxLength',
                style: TextStyle(color: chromeFg.withAlpha(150), fontSize: 11),
              ),
            ),
        ],
      ),
    );
  }
}

/// يرفع القصة بعد إغلاق الشاشة؛ المؤشر في دائرة «قصتك» يدلّ على التقدّم.
Future<void> _uploadStory(
  ProviderContainer c,
  ScaffoldMessengerState messenger, {
  Uint8List? bytes,
  required String mime,
  required String text,
  double? textDx,
  double? textDy,
  double? textScale,
  String? textFont,
  int? textColor,
  int? bgColor,
}) async {
  try {
    final repo = c.read(socialRepositoryProvider);
    String? url;
    if (bytes != null) url = await repo.uploadPostImage(bytes, mime);
    await repo.addStory(
      text,
      imageUrl: url,
      textDx: textDx,
      textDy: textDy,
      textScale: textScale,
      textFont: textFont,
      textColor: textColor,
      bgColor: bgColor,
    );
    c.invalidate(storiesProvider);
    // نبقي المؤشر حتى تصل القصة الجديدة إلى القائمة.
    try {
      await c.read(storiesProvider.future);
    } catch (_) {}
    c.read(pendingStoryProvider.notifier).state = null;
    messenger.showSnackBar(const SnackBar(content: Text('تمت إضافة قصتك')));
  } catch (_) {
    c.read(pendingStoryProvider.notifier).state = null;
    messenger.showSnackBar(const SnackBar(
        content:
            Text('تعذّر نشر القصة. تأكد من الاتصال وتشغيل update14.sql وupdate15.sql')));
  }
}
