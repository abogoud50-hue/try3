import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../app_studio.dart';
import '../../../../core/icons/app_icons.dart';
import '../../../../core/theme/app_fonts.dart';
import '../../../../core/theme/theme_x.dart';
import '../../../../core/widgets/user_avatar.dart';
import '../../../../data/providers.dart';
import 'story_image_editor.dart';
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
  static const double _toolsW = 64;

  final _text = TextEditingController();
  final _focus = FocusNode();
  final _boxKey = GlobalKey();

  bool _busy = false;
  Uint8List? _image;
  String _mime = 'image/jpeg';

  Color _bg = storyBackgrounds.first;

  /// خط النص ولونه (اللون null = تلقائي حسب الخلفية).
  String _font = AppFonts.plexKey;
  Color? _textColor;

  /// مركز النص (-1..1 من الشاشة) وحجمه (معامل). يتحكم بهما المستخدم يدوياً.
  double _tx = 0;
  double _ty = 0;
  double _scale = 1;

  /// إزاحة الصورة عن المركز (-1..1) وحجمها.
  double _imgDx = 0;
  double _imgDy = 0;
  double _imgScale = 1;

  /// العنصر الذي يتحكم به السحب/القرص/الشريط.
  _Target _target = _Target.text;
  double _s0 = 1;
  int _lastCount = 0;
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
      _imgDx = 0;
      _imgDy = 0;
      _imgScale = 1;
      if (bytes != null) {
        _mime = 'image/png';
        if (!_posTouched) {
          _tx = 0;
          _ty = 0.7; // التعليق أسفل الصورة افتراضياً
        }
      } else {
        _target = _Target.text;
        if (!_posTouched) {
          _tx = 0;
          _ty = 0;
        }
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
      final edited = await openStoryImageEditor(context, bytes);
      if (!mounted || edited == null) return;
      _setImage(edited);
    } catch (_) {
      _toast('تعذّر اختيار الصورة');
    }
  }

  Future<Color?> _colorSheet(List<Color> colors, Color? current,
      {bool withAuto = false}) {
    _focus.unfocus();
    return showModalBottomSheet<Color>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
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

  Future<void> _pickBackground() async {
    final c = await _colorSheet(storyBackgrounds, _bg);
    if (c != null && mounted) setState(() => _bg = c);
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

  Future<void> _pickFont() async {
    _focus.unfocus();
    final k = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final f in AppFonts.library)
              ListTile(
                title: Text(
                  'قصة جديدة · ${f.label}',
                  style: AppFonts.style(
                      f.key, const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                ),
                trailing: f.key == _font
                    ? const AppIcon(Icons.check_rounded)
                    : null,
                onTap: () => Navigator.pop(ctx, f.key),
              ),
          ],
        ),
      ),
    );
    if (k != null && mounted) setState(() => _font = k);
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
        textDx: _tx,
        textDy: _ty,
        textScale: hasText ? _scale : null,
        imgDx: _image != null ? _imgDx : null,
        imgDy: _image != null ? _imgDy : null,
        imgScale: _image != null ? _imgScale : null,
        textFont: hasText ? _font : null,
        textColor: hasText ? _textColor?.value : null,
        // ignore: deprecated_member_use
        bgColor: _bg.value,
      );
      ref.invalidate(storiesProvider);
      navigator.pop();
      messenger.showSnackBar(const SnackBar(content: Text('تمت إضافة قصتك')));
    } catch (_) {
      if (mounted) setState(() => _busy = false);
      messenger.showSnackBar(const SnackBar(
          content: Text('تعذّر نشر القصة. تأكد من تشغيل update14 وupdate15 وupdate16')));
    }
  }

  // ── تحكم يدوي: سحب = تحريك (أعلى/أسفل/يمين/يسار) وقرص = حجم، بلا تدوير ──
  _Target _hitTarget(Offset global) {
    if (_image == null) return _Target.text;
    final rb = _boxKey.currentContext?.findRenderObject() as RenderBox?;
    if (_text.text.isNotEmpty && rb != null && rb.attached) {
      final r = (rb.localToGlobal(Offset.zero) & rb.size).inflate(18);
      if (r.contains(global)) return _Target.text;
    }
    return _Target.image;
  }

  double get _curScale => _target == _Target.text ? _scale : _imgScale;

  void _onScaleStart(ScaleStartDetails d) {
    setState(() => _target = _hitTarget(d.focalPoint));
    _s0 = _curScale;
    _lastCount = d.pointerCount;
  }

  void _onScaleUpdate(ScaleUpdateDetails d, Size screen) {
    // عند إضافة/رفع إصبع تُعاد قيمة d.scale إلى 1: نثبّت الأساس من جديد
    if (d.pointerCount != _lastCount) {
      _lastCount = d.pointerCount;
      _s0 = _curScale;
    }
    final dx = 2 * d.focalPointDelta.dx / screen.width;
    final dy = 2 * d.focalPointDelta.dy / screen.height;
    setState(() {
      _posTouched = true;
      if (_target == _Target.text) {
        _tx = (_tx + dx).clamp(-1.0, 1.0);
        _ty = (_ty + dy).clamp(-1.0, 1.0);
        if (d.pointerCount >= 2) _scale = (_s0 * d.scale).clamp(0.5, 3.0);
      } else {
        _imgDx = (_imgDx + dx).clamp(-1.5, 1.5);
        _imgDy = (_imgDy + dy).clamp(-1.5, 1.5);
        if (d.pointerCount >= 2) {
          _imgScale = (_s0 * d.scale).clamp(0.3, 4.0);
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(currentUserProvider);
    final screen = MediaQuery.sizeOf(context);
    final pad = MediaQuery.paddingOf(context);
    final bannerBg = context.colors.surface;
    final bannerFg = context.colors.onSurface;
    // ignore: deprecated_member_use
    final fg = storyForeground(_bg.value);
    final topInset = pad.top + _appBarH;

    return Scaffold(
      backgroundColor: _bg,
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
              style: FilledButton.styleFrom(
                minimumSize: const Size(72, 40),
                backgroundColor: bannerFg,
                foregroundColor: bannerBg,
                disabledBackgroundColor: bannerFg.withAlpha(30),
                disabledForegroundColor: bannerFg.withAlpha(90),
              ),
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
        borderRadius: BorderRadius.circular(16),
        onTap: _busy ? null : () => showStoryPrivacySheet(context),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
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
            borderRadius: BorderRadius.circular(14),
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
        tool(Icons.font_download_outlined, 'الخط', _pickFont),
        tool(Icons.format_color_text_rounded, 'لون النص', _pickTextColor),
        tool(Icons.palette_outlined, 'الخلفية', _pickBackground),
        if (_image == null)
          tool(Icons.add_photo_alternate_outlined, 'إضافة صورة', _pickImage)
        else ...[
          tool(Icons.swap_horiz_rounded, 'استبدال', _pickImage),
          tool(Icons.delete_outline_rounded, 'حذف', () => _setImage(null)),
        ],
        if (_image != null && _text.text.isNotEmpty)
          tool(
            Icons.open_with_rounded,
            _target == _Target.text ? 'تحكم: نص' : 'تحكم: صورة',
            () => setState(() => _target =
                _target == _Target.text ? _Target.image : _Target.text),
          ),
        if ((_target == _Target.text && _text.text.isNotEmpty) ||
            (_target == _Target.image && _image != null))
          _sizeSlider(fg),
      ],
    );
  }

  /// شريط الحجم عمودي (للعنصر المحدّد): الزائد في الأعلى والناقص في الأسفل.
  Widget _sizeSlider(Color fg) {
    final isText = _target == _Target.text;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppIcon(Icons.add_rounded, size: 20, color: fg),
        SizedBox(
          width: 34,
          height: 130,
          child: RotatedBox(
            quarterTurns: 3,
            child: Slider(
              value: isText ? _scale : _imgScale,
              min: isText ? 0.5 : 0.3,
              max: isText ? 3 : 4,
              activeColor: fg,
              inactiveColor: fg.withAlpha(50),
              onChanged: (v) => setState(() {
                if (isText) {
                  _scale = v;
                } else {
                  _imgScale = v;
                }
              }),
            ),
          ),
        ),
        AppIcon(Icons.remove_rounded, size: 20, color: fg),
      ],
    );
  }

  Widget _canvas(Size screen, Color chromeFg) {
    final cfg = AppStudio.config.value;
    final w = screen.width;
    final h = screen.height;
    final textFg = _textColor ?? chromeFg;
    final base = cfg.dbl(_image != null ? 'storyTextSizeImg' : 'storyTextSize');
    final fontPx = base * _scale * storyFontFactor(w);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      // قبل وضع الصورة: الضغط في أي مكان يفتح الكيبورد
      onTap: _image == null ? _focus.requestFocus : null,
      onScaleStart: _onScaleStart,
      onScaleUpdate: (d) => _onScaleUpdate(d, screen),
      child: Stack(
        children: [
          if (_image != null)
            Positioned.fill(
              child: Transform(
                alignment: Alignment.center,
                transform: Matrix4.identity()
                  ..translate(_imgDx * w / 2, _imgDy * h / 2)
                  ..scale(_imgScale),
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: Image.memory(_image!,
                          fit: BoxFit.contain, width: double.infinity),
                    ),
                  ),
                ),
              ),
            ),
          Positioned(
            left: (_tx + 1) / 2 * w,
            top: (_ty + 1) / 2 * h,
            child: FractionalTranslation(
              translation: const Offset(-0.5, -0.5),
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
                    // الأيقونة بدل العبارات التوضيحية
                    if (_text.text.isEmpty)
                      IgnorePointer(
                        child: AppIcon(Icons.text_fields_rounded,
                            size: 30, color: chromeFg.withAlpha(90)),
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
                          contentPadding:
                              EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                        ),
                      ),
                    ),
                  ],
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

enum _Target { text, image }
