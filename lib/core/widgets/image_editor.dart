import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import '../theme/theme_x.dart';
import 'package:flutter/rendering.dart';

import '../icons/app_icons.dart';
import 'story_ui.dart';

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
  bool allowDraw = false,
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
        allowDraw: allowDraw,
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
    this.allowDraw = false,
    this.title = 'تعديل الصورة',
  });

  final Uint8List bytes;
  final String initialRatio;
  final Color initialBackground;
  final bool initialBlurBackground;
  final bool allowRatio;

  /// أدوات الرسم والكتابة والإشارة (قلم، نص، سهم، دائرة).
  final bool allowDraw;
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

  // الرسم والكتابة: إحداثيات مُطبَّعة (0..1) داخل الإطار.
  final List<_Ann> _anns = [];
  String _tool = 'move'; // move | pen | text | arrow | circle
  Color _penColor = const Color(0xFFFF3B30);
  double _penW = 5; // بكسل على عرض ٣٦٠
  double _textSz = 28;
  int? _sel;
  int? _dragText;
  _Ann? _cur;
  Size _frameSize = const Size(360, 360);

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
    setState(() {
      _saving = true;
      _sel = null;
    });
    await WidgetsBinding.instance.endOfFrame;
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

  Offset _norm(Offset p) => Offset(
      (p.dx / _frameSize.width).clamp(0.0, 1.0).toDouble(),
      (p.dy / _frameSize.height).clamp(0.0, 1.0).toDouble());

  int? _hitText(Offset p) {
    for (var i = _anns.length - 1; i >= 0; i--) {
      final a = _anns[i];
      if (a.kind == 'text' &&
          _AnnPainter.textRect(a, _frameSize).inflate(10).contains(p)) {
        return i;
      }
    }
    return null;
  }

  void _drawStart(Offset p) {
    setState(() {
      if (_tool == 'text') {
        _dragText = _hitText(p);
        if (_dragText != null) _sel = _dragText;
        return;
      }
      _sel = null;
      final a = _Ann(_tool, _penColor, _penW / 360);
      a.pts.add(_norm(p));
      _cur = a;
      _anns.add(a);
    });
  }

  void _drawUpdate(Offset p) {
    setState(() {
      if (_tool == 'text') {
        final i = _dragText;
        if (i != null) _anns[i].pos = _norm(p);
        return;
      }
      final a = _cur;
      if (a == null) return;
      if (_tool == 'pen') {
        a.pts.add(_norm(p));
      } else {
        if (a.pts.length > 1) a.pts.removeLast();
        a.pts.add(_norm(p));
      }
    });
  }

  void _drawEnd() {
    final a = _cur;
    _cur = null;
    _dragText = null;
    if (a != null && a.kind != 'pen') {
      final d = a.pts.length < 2
          ? 0.0
          : ((a.pts.first - a.pts.last).distance * _frameSize.width);
      if (d < 6) setState(() => _anns.remove(a));
    }
  }

  Future<String?> _askText(String initial) {
    final c = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('اكتب النص'),
        content: TextField(
          controller: c,
          autofocus: true,
          maxLines: 3,
          minLines: 1,
          maxLength: 120,
          textDirection: TextDirection.rtl,
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, c.text.trim()),
              child: const Text('تم')),
        ],
      ),
    );
  }

  Future<void> _textTap(Offset p) async {
    final i = _hitText(p);
    if (i != null) {
      if (_sel == i) {
        final t = await _askText(_anns[i].text);
        if (t == null || !mounted) return;
        setState(() {
          if (t.isEmpty) {
            _anns.removeAt(i);
            _sel = null;
          } else {
            _anns[i].text = t;
          }
        });
      } else {
        setState(() {
          _sel = i;
          _textSz = (_anns[i].w * 360).clamp(14.0, 64.0).toDouble();
        });
      }
      return;
    }
    final t = await _askText('');
    if (t == null || t.isEmpty || !mounted) return;
    setState(() {
      final a = _Ann('text', _penColor, _textSz / 360, text: t);
      a.pos = _norm(p);
      _anns.add(a);
      _sel = _anns.length - 1;
    });
  }

  void _setColor(Color c) => setState(() {
        _penColor = c;
        final i = _sel;
        if (i != null && i < _anns.length && _anns[i].kind == 'text') {
          _anns[i].color = c;
        }
      });

  void _setSize(double v) => setState(() {
        if (_tool == 'text') {
          _textSz = v;
          final i = _sel;
          if (i != null && i < _anns.length) _anns[i].w = v / 360;
        } else {
          _penW = v;
        }
      });

  Widget _drawControls() {
    const tools = <(String, IconData, String)>[
      ('move', Icons.open_with_rounded, 'تحريك'),
      ('pen', Icons.brush_rounded, 'قلم'),
      ('text', Icons.text_fields_rounded, 'نص'),
      ('arrow', Icons.north_east_rounded, 'سهم'),
      ('circle', Icons.circle_outlined, 'دائرة'),
    ];
    final isText = _tool == 'text';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _label('رسم وكتابة وإشارة'),
        SizedBox(
          height: 40,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (final t in tools)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: ChoiceChip(
                    avatar: Icon(t.$2, size: 16),
                    label: Text(t.$3),
                    selected: _tool == t.$1,
                    onSelected: (_) => setState(() {
                      _tool = t.$1;
                      _sel = null;
                    }),
                  ),
                ),
            ],
          ),
        ),
        if (_tool != 'move') ...[
          const SizedBox(height: 6),
          SizedBox(
            height: 38,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final c in _kPenColors)
                  GestureDetector(
                    onTap: () => _setColor(c),
                    child: Container(
                      width: 32,
                      height: 32,
                      margin: const EdgeInsetsDirectional.only(end: 8),
                      decoration: BoxDecoration(
                        color: c,
                        shape: BoxShape.circle,
                        border: Border.all(
                            width: 3,
                            color: _penColor.value == c.value
                                ? Colors.white
                                : Colors.white24),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Row(
            children: [
              Text(isText ? 'الحجم' : 'السماكة',
                  style: const TextStyle(color: Colors.white70, fontSize: 12)),
              Expanded(
                child: Slider(
                  value: (isText ? _textSz : _penW)
                      .clamp(isText ? 14.0 : 2.0, isText ? 64.0 : 18.0)
                      .toDouble(),
                  min: isText ? 14 : 2,
                  max: isText ? 64 : 18,
                  onChanged: _setSize,
                ),
              ),
            ],
          ),
          if (isText)
            const Text('اضغط على الصورة لإضافة نص، واسحبه لتحريكه، واضغط عليه مرتين للتعديل.',
                style: TextStyle(color: Colors.white54, fontSize: 11)),
        ],
        Row(
          children: [
            _tool0(Icons.undo_rounded, 'تراجع', _anns.isEmpty ? null : () {
              setState(() {
                _anns.removeLast();
                _sel = null;
              });
            }),
            _tool0(
                Icons.delete_outline_rounded,
                'حذف المحدد',
                (_sel == null || _sel! >= _anns.length)
                    ? null
                    : () => setState(() {
                          _anns.removeAt(_sel!);
                          _sel = null;
                        })),
            _tool0(Icons.layers_clear_outlined, 'مسح الكل',
                _anns.isEmpty ? null : () => setState(() {
                      _anns.clear();
                      _sel = null;
                    })),
          ],
        ),
        const SizedBox(height: 4),
      ],
    );
  }

  Widget _tool0(IconData icon, String label, VoidCallback? onTap) =>
      TextButton.icon(
        style: storyToolStyle(),
        onPressed: onTap,
        icon: Icon(icon, size: 18, color: onTap == null ? Colors.white30 : Colors.white),
        label: Text(label, style: TextStyle(color: onTap == null ? Colors.white30 : null)),
      );

  Widget _canvas() {
    return LayoutBuilder(builder: (context, box) {
      final maxW = box.maxWidth, maxH = box.maxHeight;
      var w = maxW, h = w / _aspect;
      if (h > maxH) {
        h = maxH;
        w = h * _aspect;
      }
      final frame = Size(w, h);
      _frameSize = frame;
      return Center(
        child: SizedBox(
          width: w,
          height: h,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: _tool == 'text' ? (d) => _textTap(d.localPosition) : null,
            onScaleStart: (d) {
              _gScale = _scale;
              _gOff = _off;
              _gFocal = d.localFocalPoint;
              if (_tool != 'move') _drawStart(d.localFocalPoint);
            },
            onScaleEnd: (_) {
              _drawEnd();
            },
            onScaleUpdate: (d) {
              if (_tool != 'move') {
                _drawUpdate(d.localFocalPoint);
                return;
              }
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
                    if (_anns.isNotEmpty)
                      Positioned.fill(
                        child: IgnorePointer(
                          child: CustomPaint(
                              painter: _AnnPainter(
                                  List.of(_anns), _saving ? null : _sel)),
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
              style: storyFilledStyle(
                  bg: Colors.white,
                  fg: Colors.black87,
                  minimumSize: const Size(84, 40)),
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
                  ConstrainedBox(
                    constraints: BoxConstraints(
                        maxHeight: MediaQuery.of(context).size.height * 0.45),
                    child: SingleChildScrollView(child: _controls(context)),
                  ),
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
        color: const Color(0xFF1C1C1C),
        borderRadius: storySheetRadius,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.allowDraw) _drawControls(),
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
              _toolButton(Icons.fit_screen_rounded, 'احتواء', _reset),
              _toolButton(Icons.crop_free_rounded, 'ملء الإطار', () {
                final box = _boundary.currentContext?.size;
                if (box == null) return;
                setState(() {
                  _scale = _coverScale(box);
                  _off = Offset.zero;
                });
              }),
              _toolButton(Icons.rotate_right_rounded, 'تدوير', () {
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

  Widget _toolButton(IconData icon, String label, VoidCallback onTap) =>
      TextButton.icon(
        style: storyToolStyle(),
        onPressed: onTap,
        icon: AppIcon(icon, color: Colors.white, size: 20),
        label: Text(label),
      );
}

const List<Color> _kPenColors = [
  Color(0xFFFF3B30),
  Color(0xFFFFD60A),
  Color(0xFF34C759),
  Color(0xFF0A84FF),
  Color(0xFFFF2D92),
  Colors.white,
  Colors.black,
];

/// عنصر رسم/كتابة فوق الصورة (إحداثيات مُطبَّعة داخل الإطار).
class _Ann {
  _Ann(this.kind, this.color, this.w, {this.text = ''}) : pos = Offset.zero;

  final String kind; // pen | arrow | circle | text
  Color color;
  double w; // سماكة الخط أو حجم الخط، كنسبة من عرض الإطار
  final List<Offset> pts = [];
  String text;
  Offset pos;
}

class _AnnPainter extends CustomPainter {
  _AnnPainter(this.anns, this.selected);

  final List<_Ann> anns;
  final int? selected;

  static TextPainter _tp(_Ann a, Size size) => TextPainter(
        text: TextSpan(
          text: a.text,
          style: TextStyle(
            color: a.color,
            fontSize: a.w * size.width,
            fontWeight: FontWeight.w800,
            height: 1.2,
            shadows: const [Shadow(color: Colors.black54, blurRadius: 3)],
          ),
        ),
        textDirection: TextDirection.rtl,
        textAlign: TextAlign.center,
      )..layout(maxWidth: size.width * 0.9);

  static Rect textRect(_Ann a, Size size) {
    final tp = _tp(a, size);
    final c = Offset(a.pos.dx * size.width, a.pos.dy * size.height);
    return Rect.fromCenter(center: c, width: tp.width, height: tp.height);
  }

  @override
  void paint(Canvas canvas, Size size) {
    for (var i = 0; i < anns.length; i++) {
      final a = anns[i];
      final paint = Paint()
        ..color = a.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = a.w * size.width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      Offset px(Offset n) => Offset(n.dx * size.width, n.dy * size.height);
      switch (a.kind) {
        case 'pen':
          if (a.pts.length == 1) {
            canvas.drawCircle(px(a.pts.first), paint.strokeWidth / 2,
                paint..style = PaintingStyle.fill);
          } else {
            final path = Path()..moveTo(px(a.pts.first).dx, px(a.pts.first).dy);
            for (final q in a.pts.skip(1)) {
              path.lineTo(px(q).dx, px(q).dy);
            }
            canvas.drawPath(path, paint);
          }
        case 'arrow':
          if (a.pts.length < 2) break;
          final p0 = px(a.pts.first), p1 = px(a.pts.last);
          canvas.drawLine(p0, p1, paint);
          final ang = math.atan2(p1.dy - p0.dy, p1.dx - p0.dx);
          final len = math.max(14.0, paint.strokeWidth * 4);
          for (final da in const [0.5, -0.5]) {
            canvas.drawLine(
                p1,
                p1 - Offset(math.cos(ang + da), math.sin(ang + da)) * len,
                paint);
          }
        case 'circle':
          if (a.pts.length < 2) break;
          canvas.drawOval(
              Rect.fromPoints(px(a.pts.first), px(a.pts.last)), paint);
        case 'text':
          final tp = _tp(a, size);
          final r = textRect(a, size);
          tp.paint(canvas, r.topLeft);
          if (selected == i) {
            canvas.drawRRect(
                RRect.fromRectAndRadius(r.inflate(6), const Radius.circular(6)),
                Paint()
                  ..color = Colors.white
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = 1.5);
          }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _AnnPainter old) => true;
}
