import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import '../theme/theme_x.dart';
import 'package:flutter/rendering.dart';

import '../icons/app_icons.dart';

/// محرر الصور المشترك (القصة + المنشور).
/// - قص بإطار بنسبة قابلة للاختيار
/// - تكبير/تصغير بالقرص أو بالمنزلق، وتحريك الصورة بالسحب
/// - تدوير 90°
/// - خلفية: لون ثابت أو نسخة ضبابية من الصورة نفسها
/// يُرجع الصورة النهائية PNG جاهزة للرفع، أو null عند الإلغاء.
Future<Uint8List?> openImageEditor(
  BuildContext context,
  Uint8List bytes, {
  String initialRatio = 'original',
  Color initialBackground = Colors.black,
  bool initialBlurBackground = false,
  bool allowRatio = true,
  String title = 'تعديل الصورة',
}) {
  return Navigator.of(context, rootNavigator: true).push<Uint8List>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => ImageEditorScreen(
        bytes: bytes,
        initialRatio: initialRatio,
        initialBackground: initialBackground,
        initialBlurBackground: initialBlurBackground,
        allowRatio: allowRatio,
        title: title,
      ),
    ),
  );
}

const Map<String, String> _kFrames = {
  'original': 'الأصلي',
  '1:1': '١:١',
  '4:5': '٤:٥',
  '16:9': '١٦:٩',
  '9:16': '٩:١٦',
};

double? _frameAspect(String k) => switch (k) {
      '1:1' => 1,
      '4:5' => 4 / 5,
      '16:9' => 16 / 9,
      '9:16' => 9 / 16,
      _ => null,
    };

const List<Color> _kBgColors = [
  Colors.black,
  Colors.white,
  Color(0xFF1A1A1A),
  Color(0xFF6A3DF0),
  Color(0xFFFF4F8B),
  Color(0xFF291B17),
  Color(0xFF3C504A),
  Color(0xFF1E88E5),
  Color(0xFFFFB300),
];

class ImageEditorScreen extends StatefulWidget {
  const ImageEditorScreen({
    super.key,
    required this.bytes,
    this.initialRatio = 'original',
    this.initialBackground = Colors.black,
    this.initialBlurBackground = false,
    this.allowRatio = true,
    this.title = 'تعديل الصورة',
  });

  final Uint8List bytes;
  final String initialRatio;
  final Color initialBackground;
  final bool initialBlurBackground;
  final bool allowRatio;
  final String title;

  @override
  State<ImageEditorScreen> createState() => _ImageEditorScreenState();
}

class _ImageEditorScreenState extends State<ImageEditorScreen> {
  final _boundary = GlobalKey();

  ui.Image? _img;
  String _frame = 'original';
  Color _bg = Colors.black;
  bool _blurBg = false;
  int _turns = 0; // أرباع دورة
  double _scale = 1; // 1 = احتواء كامل داخل الإطار
  Offset _off = Offset.zero; // كنسبة من أبعاد الإطار
  bool _saving = false;

  // حالة إيماءة القرص
  double _gScale = 1;
  Offset _gOff = Offset.zero;
  Offset _gFocal = Offset.zero;

  @override
  void initState() {
    super.initState();
    _frame = _kFrames.containsKey(widget.initialRatio)
        ? widget.initialRatio
        : 'original';
    _bg = widget.initialBackground;
    _blurBg = widget.initialBlurBackground;
    _load();
  }

  Future<void> _load() async {
    try {
      final codec = await ui.instantiateImageCodec(widget.bytes);
      final f = await codec.getNextFrame();
      if (!mounted) return;
      setState(() => _img = f.image);
    } catch (_) {
      if (mounted) Navigator.of(context).pop();
    }
  }

  @override
  void dispose() {
    _img?.dispose();
    super.dispose();
  }

  /// أبعاد الصورة بعد التدوير.
  Size get _imgSize {
    final i = _img!;
    final w = i.width.toDouble(), h = i.height.toDouble();
    return _turns.isOdd ? Size(h, w) : Size(w, h);
  }

  double get _aspect {
    final fixed = _frameAspect(_frame);
    if (fixed != null) return fixed;
    final s = _imgSize;
    // حدّ أقصى للطول كي لا يتجاوز الإطار الشاشة
    return (s.width / s.height).clamp(0.5, 2.0).toDouble();
  }

  /// مقياس «ملء الإطار» نسبةً إلى «الاحتواء».
  double _coverScale(Size frame) {
    final s = _imgSize;
    final fit = (frame.width / s.width) < (frame.height / s.height)
        ? frame.width / s.width
        : frame.height / s.height;
    final cover = (frame.width / s.width) > (frame.height / s.height)
        ? frame.width / s.width
        : frame.height / s.height;
    return cover / fit;
  }

  void _reset() => setState(() {
        _scale = 1;
        _off = Offset.zero;
      });

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final ro =
          _boundary.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final w = ro.size.width;
      final ratio = (1080 / w).clamp(1.0, 4.0).toDouble();
      final image = await ro.toImage(pixelRatio: ratio);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (!mounted) return;
      if (data == null) throw StateError('encode');
      Navigator.of(context).pop(data.buffer.asUint8List());
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('تعذّر حفظ التعديل')));
    }
  }

  Widget _canvas() {
    return LayoutBuilder(builder: (context, box) {
      final maxW = box.maxWidth, maxH = box.maxHeight;
      var w = maxW, h = w / _aspect;
      if (h > maxH) {
        h = maxH;
        w = h * _aspect;
      }
      final frame = Size(w, h);
      return Center(
        child: SizedBox(
          width: w,
          height: h,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onScaleStart: (d) {
              _gScale = _scale;
              _gOff = _off;
              _gFocal = d.localFocalPoint;
            },
            onScaleUpdate: (d) {
              setState(() {
                _scale = (_gScale * d.scale).clamp(0.3, 6.0).toDouble();
                final delta = d.localFocalPoint - _gFocal;
                _off = _gOff + Offset(delta.dx / w, delta.dy / h);
              });
            },
            child: ClipRect(
              child: RepaintBoundary(
                key: _boundary,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ColoredBox(color: _bg),
                    if (_blurBg)
                      ImageFiltered(
                        imageFilter: ui.ImageFilter.blur(
                            sigmaX: 22,
                            sigmaY: 22,
                            tileMode: TileMode.clamp),
                        child: _rawImage(frame, cover: true),
                      ),
                    Transform.translate(
                      offset: Offset(_off.dx * w, _off.dy * h),
                      child: Transform.scale(
                        scale: _scale,
                        child: _rawImage(frame),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    });
  }

  Widget _rawImage(Size frame, {bool cover = false}) => SizedBox(
        width: frame.width,
        height: frame.height,
        child: RotatedBox(
          quarterTurns: _turns,
          child: RawImage(
            image: _img,
            fit: cover ? BoxFit.cover : BoxFit.contain,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final ready = _img != null;
    return Scaffold(
      backgroundColor: const Color(0xFF111111),
      appBar: AppBar(
        backgroundColor: const Color(0xFF111111),
        foregroundColor: Colors.white,
        leading: IconButton(
          icon: const AppIcon(Icons.close_rounded, color: Colors.white),
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
        ),
        title: Text(widget.title,
            style: const TextStyle(
                color: Colors.white, fontWeight: FontWeight.w800)),
        actions: [
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 12),
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: Colors.black87,
                minimumSize: const Size(84, 40),
              ),
              onPressed: ready && !_saving ? _save : null,
              child: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('تم'),
            ),
          ),
        ],
      ),
      body: !ready
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              child: Column(
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: _canvas(),
                    ),
                  ),
                  _controls(context),
                ],
              ),
            ),
    );
  }

  Widget _label(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(t,
            style: const TextStyle(
                color: Colors.white70,
                fontSize: 12,
                fontWeight: FontWeight.w700)),
      );

  Widget _controls(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      decoration: BoxDecoration(
        color: Color(0xFF1C1C1C),
        borderRadius: BorderRadius.vertical(top: Radius.circular(dsL)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // التكبير
          Row(
            children: [
              const AppIcon(Icons.zoom_out_rounded,
                  color: Colors.white70, size: 20),
              Expanded(
                child: Slider(
                  value: _scale.clamp(0.3, 6.0).toDouble(),
                  min: 0.3,
                  max: 6.0,
                  onChanged: (v) => setState(() => _scale = v),
                ),
              ),
              const AppIcon(Icons.zoom_in_rounded,
                  color: Colors.white70, size: 20),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              _tool(Icons.fit_screen_rounded, 'احتواء', _reset),
              _tool(Icons.crop_free_rounded, 'ملء الإطار', () {
                final box = _boundary.currentContext?.size;
                if (box == null) return;
                setState(() {
                  _scale = _coverScale(box);
                  _off = Offset.zero;
                });
              }),
              _tool(Icons.rotate_right_rounded, 'تدوير', () {
                setState(() {
                  _turns = (_turns + 1) % 4;
                  _scale = 1;
                  _off = Offset.zero;
                });
              }),
            ],
          ),
          if (widget.allowRatio) ...[
            const SizedBox(height: 8),
            _label('إطار القص'),
            SizedBox(
              height: 38,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final e in _kFrames.entries)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: ChoiceChip(
                        label: Text(e.value),
                        selected: _frame == e.key,
                        onSelected: (_) => setState(() {
                          _frame = e.key;
                          _scale = 1;
                          _off = Offset.zero;
                        }),
                      ),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 8),
          _label('الخلفية'),
          SizedBox(
            height: 38,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: ChoiceChip(
                    avatar: const AppIcon(Icons.blur_on_rounded, size: 16),
                    label: const Text('ضبابية'),
                    selected: _blurBg,
                    onSelected: (v) => setState(() => _blurBg = v),
                  ),
                ),
                for (final c in _kBgColors)
                  GestureDetector(
                    onTap: () => setState(() {
                      _bg = c;
                      _blurBg = false;
                    }),
                    child: Container(
                      width: 34,
                      height: 34,
                      margin: const EdgeInsetsDirectional.only(end: 8),
                      decoration: BoxDecoration(
                        color: c,
                        shape: BoxShape.circle,
                        border: Border.all(
                          width: 3,
                          color: (!_blurBg && _bg.value == c.value)
                              ? Colors.white
                              : Colors.white24,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _tool(IconData icon, String label, VoidCallback onTap) =>
      TextButton.icon(
        style: TextButton.styleFrom(foregroundColor: Colors.white),
        onPressed: onTap,
        icon: AppIcon(icon, color: Colors.white, size: 20),
        label: Text(label),
      );
}
