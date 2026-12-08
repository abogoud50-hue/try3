import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../icons/app_icons.dart';
import '../theme/theme_x.dart';

/// محرر صورة القصة: قص يدوي بالمربع (سحب الزوايا والحواف والتحريك)،
/// مع نسب ثابتة اختيارية، وتدوير وعكس. يتبع وضع التطبيق (فاتح/داكن).
/// يُرجع الصورة PNG بعد القص، أو null عند الإلغاء.
Future<Uint8List?> openStoryImageEditor(
  BuildContext context,
  Uint8List bytes, {
  String initialRatio = 'free',
}) {
  return Navigator.of(context, rootNavigator: true).push<Uint8List>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) =>
          StoryImageEditorScreen(bytes: bytes, initialRatio: initialRatio),
    ),
  );
}

const List<(String, String)> _kRatios = [
  ('free', 'حر'),
  ('original', 'الأصلي'),
  ('1:1', '١:١'),
  ('4:5', '٤:٥'),
  ('9:16', '٩:١٦'),
  ('16:9', '١٦:٩'),
];

class _EditState {
  const _EditState(this.turns, this.flip, this.crop, this.ratio);
  final int turns;
  final bool flip;

  /// منطقة القص كنسب 0..1 داخل الصورة بعد التدوير والعكس.
  final Rect crop;
  final String ratio;
}

enum _Handle { none, move, tl, tr, bl, br, left, right, top, bottom }

class StoryImageEditorScreen extends StatefulWidget {
  const StoryImageEditorScreen({
    super.key,
    required this.bytes,
    this.initialRatio = 'free',
  });

  final Uint8List bytes;
  final String initialRatio;

  @override
  State<StoryImageEditorScreen> createState() => _StoryImageEditorScreenState();
}

class _StoryImageEditorScreenState extends State<StoryImageEditorScreen> {
  static const double _minPx = 56;
  static const double _slop = 30;

  ui.Image? _img;
  int _turns = 0;
  bool _flip = false;
  Rect _crop = const Rect.fromLTWH(0, 0, 1, 1);
  String _ratio = 'free';
  bool _showRatios = false;
  bool _saving = false;
  bool _dragging = false;

  final List<_EditState> _undo = [];
  final List<_EditState> _redo = [];

  // حالة السحب الجارية
  _Handle _handle = _Handle.none;
  Offset _grab = Offset.zero;
  Rect _imgRect = Rect.zero;

  @override
  void initState() {
    super.initState();
    _ratio = _kRatios.any((e) => e.$1 == widget.initialRatio)
        ? widget.initialRatio
        : 'free';
    _load();
  }

  Future<void> _load() async {
    try {
      final codec = await ui.instantiateImageCodec(widget.bytes);
      final f = await codec.getNextFrame();
      if (!mounted) return;
      setState(() {
        _img = f.image;
        final a = _aspectOf(_ratio);
        if (a != null) _crop = _fitRatio(a);
      });
    } catch (_) {
      if (mounted) Navigator.of(context).pop();
    }
  }

  @override
  void dispose() {
    _img?.dispose();
    super.dispose();
  }

  // ── أبعاد ونسب ──
  Size get _dims {
    final i = _img!;
    final w = i.width.toDouble(), h = i.height.toDouble();
    return _turns.isOdd ? Size(h, w) : Size(w, h);
  }

  double? _aspectOf(String key) => switch (key) {
        '1:1' => 1,
        '4:5' => 4 / 5,
        '9:16' => 9 / 16,
        '16:9' => 16 / 9,
        'original' => _img == null ? null : _dims.width / _dims.height,
        _ => null,
      };

  /// أكبر مستطيل بنسبة [a] (عرض/ارتفاع بالبكسل) في وسط الصورة.
  Rect _fitRatio(double a) {
    final d = _dims;
    var w = d.width, h = w / a;
    if (h > d.height) {
      h = d.height;
      w = h * a;
    }
    return Rect.fromCenter(
        center: const Offset(.5, .5),
        width: w / d.width,
        height: h / d.height);
  }

  // ── السجل (تراجع/إعادة) ──
  _EditState get _snap => _EditState(_turns, _flip, _crop, _ratio);

  void _push() {
    _undo.add(_snap);
    if (_undo.length > 60) _undo.removeAt(0);
    _redo.clear();
  }

  void _restore(_EditState s) {
    _turns = s.turns;
    _flip = s.flip;
    _crop = s.crop;
    _ratio = s.ratio;
  }

  void _doUndo() {
    if (_undo.isEmpty) return;
    setState(() {
      _redo.add(_snap);
      _restore(_undo.removeLast());
    });
  }

  void _doRedo() {
    if (_redo.isEmpty) return;
    setState(() {
      _undo.add(_snap);
      _restore(_redo.removeLast());
    });
  }

  // ── عمليات ──
  void _rotate() {
    _push();
    setState(() {
      _turns = (_turns + 1) % 4;
      final a = _aspectOf(_ratio);
      if (a != null) {
        _crop = _fitRatio(a);
      } else {
        final c = _crop;
        _crop = Rect.fromLTWH(1 - c.bottom, c.left, c.height, c.width);
      }
    });
  }

  void _doFlip() {
    _push();
    setState(() {
      _flip = !_flip;
      final c = _crop;
      _crop = Rect.fromLTWH(1 - c.right, c.top, c.width, c.height);
    });
  }

  void _reset() {
    if (_turns == 0 &&
        !_flip &&
        _ratio == 'free' &&
        _crop == const Rect.fromLTWH(0, 0, 1, 1)) {
      return;
    }
    _push();
    setState(() {
      _turns = 0;
      _flip = false;
      _ratio = 'free';
      _crop = const Rect.fromLTWH(0, 0, 1, 1);
    });
  }

  void _setRatio(String key) {
    if (key == _ratio) return;
    _push();
    setState(() {
      _ratio = key;
      final a = _aspectOf(key);
      if (a != null) _crop = _fitRatio(a);
    });
  }

  // ── السحب ──
  Rect _pxCrop() => Rect.fromLTRB(
        _imgRect.left + _crop.left * _imgRect.width,
        _imgRect.top + _crop.top * _imgRect.height,
        _imgRect.left + _crop.right * _imgRect.width,
        _imgRect.top + _crop.bottom * _imgRect.height,
      );

  void _setPxCrop(Rect r) {
    _crop = Rect.fromLTRB(
      ((r.left - _imgRect.left) / _imgRect.width).clamp(0.0, 1.0),
      ((r.top - _imgRect.top) / _imgRect.height).clamp(0.0, 1.0),
      ((r.right - _imgRect.left) / _imgRect.width).clamp(0.0, 1.0),
      ((r.bottom - _imgRect.top) / _imgRect.height).clamp(0.0, 1.0),
    );
  }

  _Handle _hit(Offset p) {
    final r = _pxCrop();
    final s = math.min(_slop, r.shortestSide / 3);
    final locked = _aspectOf(_ratio) != null;
    bool near(Offset a) => (p - a).distance <= s * 1.4;
    if (near(r.topLeft)) return _Handle.tl;
    if (near(r.topRight)) return _Handle.tr;
    if (near(r.bottomLeft)) return _Handle.bl;
    if (near(r.bottomRight)) return _Handle.br;
    if (!locked) {
      final inX = p.dx > r.left && p.dx < r.right;
      final inY = p.dy > r.top && p.dy < r.bottom;
      if (inY && (p.dx - r.left).abs() <= s) return _Handle.left;
      if (inY && (p.dx - r.right).abs() <= s) return _Handle.right;
      if (inX && (p.dy - r.top).abs() <= s) return _Handle.top;
      if (inX && (p.dy - r.bottom).abs() <= s) return _Handle.bottom;
    }
    if (r.inflate(s).contains(p)) return _Handle.move;
    return _Handle.none;
  }

  Offset _cornerOf(_Handle h, Rect r) => switch (h) {
        _Handle.tl => r.topLeft,
        _Handle.tr => r.topRight,
        _Handle.bl => r.bottomLeft,
        _Handle.br => r.bottomRight,
        _Handle.left => Offset(r.left, r.center.dy),
        _Handle.right => Offset(r.right, r.center.dy),
        _Handle.top => Offset(r.center.dx, r.top),
        _Handle.bottom => Offset(r.center.dx, r.bottom),
        _ => r.center,
      };

  void _onPanStart(DragStartDetails d) {
    if (_img == null) return;
    _handle = _hit(d.localPosition);
    if (_handle == _Handle.none) return;
    _push();
    _grab = _handle == _Handle.move
        ? Offset.zero
        : _cornerOf(_handle, _pxCrop()) - d.localPosition;
    setState(() => _dragging = true);
  }

  void _onPanUpdate(DragUpdateDetails d) {
    if (_handle == _Handle.none) return;
    final img = _imgRect;
    var r = _pxCrop();

    if (_handle == _Handle.move) {
      var dx = d.delta.dx, dy = d.delta.dy;
      if (r.left + dx < img.left) dx = img.left - r.left;
      if (r.right + dx > img.right) dx = img.right - r.right;
      if (r.top + dy < img.top) dy = img.top - r.top;
      if (r.bottom + dy > img.bottom) dy = img.bottom - r.bottom;
      setState(() => _setPxCrop(r.shift(Offset(dx, dy))));
      return;
    }

    final t = d.localPosition + _grab;
    final tx = t.dx.clamp(img.left, img.right).toDouble();
    final ty = t.dy.clamp(img.top, img.bottom).toDouble();
    final a = _aspectOf(_ratio);
    final minW = math.min(_minPx, img.width);
    final minH = math.min(_minPx, img.height);

    if (a != null) {
      // نسبة ثابتة: الزاوية المقابلة هي المرساة
      final right = _handle == _Handle.tr || _handle == _Handle.br;
      final bottom = _handle == _Handle.bl || _handle == _Handle.br;
      final ax = right ? r.left : r.right;
      final ay = bottom ? r.top : r.bottom;
      var w = math.max((tx - ax).abs(), (ty - ay).abs() * a);
      final maxW = right ? img.right - ax : ax - img.left;
      final maxH = bottom ? img.bottom - ay : ay - img.top;
      w = math.min(w, maxW);
      var h = w / a;
      if (h > maxH) {
        h = maxH;
        w = h * a;
      }
      if (w < minW) {
        w = minW;
        h = w / a;
      }
      r = Rect.fromLTRB(
        right ? ax : ax - w,
        bottom ? ay : ay - h,
        right ? ax + w : ax,
        bottom ? ay + h : ay,
      );
    } else {
      var l = r.left, tp = r.top, rt = r.right, bt = r.bottom;
      switch (_handle) {
        case _Handle.tl:
          l = tx;
          tp = ty;
        case _Handle.tr:
          rt = tx;
          tp = ty;
        case _Handle.bl:
          l = tx;
          bt = ty;
        case _Handle.br:
          rt = tx;
          bt = ty;
        case _Handle.left:
          l = tx;
        case _Handle.right:
          rt = tx;
        case _Handle.top:
          tp = ty;
        case _Handle.bottom:
          bt = ty;
        default:
      }
      if (rt - l < minW) {
        if (_handle == _Handle.tl ||
            _handle == _Handle.bl ||
            _handle == _Handle.left) {
          l = rt - minW;
        } else {
          rt = l + minW;
        }
      }
      if (bt - tp < minH) {
        if (_handle == _Handle.tl ||
            _handle == _Handle.tr ||
            _handle == _Handle.top) {
          tp = bt - minH;
        } else {
          bt = tp + minH;
        }
      }
      r = Rect.fromLTRB(l, tp, rt, bt);
    }
    setState(() => _setPxCrop(r));
  }

  void _onPanEnd() {
    _handle = _Handle.none;
    if (_dragging) setState(() => _dragging = false);
  }

  // ── الحفظ ──
  Future<void> _save() async {
    if (_saving || _img == null) return;
    setState(() => _saving = true);
    try {
      final d = _dims;
      final cx = _crop.left * d.width, cy = _crop.top * d.height;
      final cw = math.max(1.0, _crop.width * d.width);
      final ch = math.max(1.0, _crop.height * d.height);
      final k = math.min(1.0, 2000 / math.max(cw, ch));
      final outW = math.max(1, (cw * k).round());
      final outH = math.max(1, (ch * k).round());

      final rec = ui.PictureRecorder();
      final canvas = Canvas(rec);
      canvas.scale(outW / cw, outH / ch);
      canvas.translate(-cx, -cy);
      _paintImage(canvas, _img!, _turns, _flip, d);
      final pic = rec.endRecording();
      final out = await pic.toImage(outW, outH);
      final data = await out.toByteData(format: ui.ImageByteFormat.png);
      out.dispose();
      pic.dispose();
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

  // ── الواجهة ──
  @override
  Widget build(BuildContext context) {
    final bg = context.colors.surface;
    final fg = context.colors.onSurface;
    final ready = _img != null;

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: Column(
          children: [
            _topBar(bg, fg, ready),
            Expanded(
              child: !ready
                  ? const Center(child: CircularProgressIndicator())
                  : Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      child: _canvas(bg, fg),
                    ),
            ),
            if (_showRatios) _ratioRow(fg),
            _bottomBar(fg, ready),
          ],
        ),
      ),
    );
  }

  Widget _topBar(Color bg, Color fg, bool ready) {
    Widget icon(IconData i, VoidCallback? onTap) => IconButton(
          onPressed: onTap,
          icon: AppIcon(i, color: onTap == null ? fg.withAlpha(70) : fg),
        );
    return SizedBox(
      height: 56,
      child: Row(
        children: [
          const SizedBox(width: 4),
          icon(Icons.close_rounded, _saving ? null : () => Navigator.pop(context)),
          Container(width: 1, height: 22, color: context.hairline),
          icon(Icons.undo_rounded, _undo.isEmpty ? null : _doUndo),
          icon(Icons.redo_rounded, _redo.isEmpty ? null : _doRedo),
          const Spacer(),
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 12),
            child: FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size(72, 40),
                backgroundColor: fg,
                foregroundColor: bg,
                disabledBackgroundColor: fg.withAlpha(30),
                disabledForegroundColor: fg.withAlpha(90),
              ),
              onPressed: ready && !_saving ? _save : null,
              child: _saving
                  ? SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: bg))
                  : const Text('حفظ'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _canvas(Color bg, Color fg) {
    return LayoutBuilder(builder: (context, box) {
      final d = _dims;
      final s = math.min(box.maxWidth / d.width, box.maxHeight / d.height);
      final w = d.width * s, h = d.height * s;
      final area = Size(box.maxWidth, box.maxHeight);
      _imgRect = Rect.fromLTWH((area.width - w) / 2, (area.height - h) / 2, w, h);

      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanStart: _onPanStart,
        onPanUpdate: _onPanUpdate,
        onPanEnd: (_) => _onPanEnd(),
        onPanCancel: _onPanEnd,
        child: SizedBox.fromSize(
          size: area,
          child: Stack(
            children: [
              Positioned.fromRect(
                rect: _imgRect,
                child: CustomPaint(
                  painter: _ImagePainter(_img!, _turns, _flip, d),
                ),
              ),
              Positioned.fill(
                child: CustomPaint(
                  painter: _CropPainter(
                    image: _imgRect,
                    crop: _pxCrop(),
                    scrim: bg.withAlpha(165),
                    line: fg,
                    grid: _dragging,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    });
  }

  Widget _ratioRow(Color fg) {
    final primary = context.colors.primary;
    return SizedBox(
      height: 46,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          for (final e in _kRatios)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: ChoiceChip(
                label: Text(e.$2),
                selected: _ratio == e.$1,
                showCheckmark: false,
                selectedColor: primary,
                labelStyle: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: _ratio == e.$1
                      ? context.colors.onPrimary
                      : fg,
                ),
                onSelected: (_) => _setRatio(e.$1),
              ),
            ),
        ],
      ),
    );
  }

  Widget _bottomBar(Color fg, bool ready) {
    Widget pill(String label, VoidCallback onTap, {bool active = false}) =>
        InkWell(
          borderRadius: BorderRadius.circular(dsL),
          onTap: ready ? onTap : null,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(dsL),
              color: active ? context.colors.primary.withAlpha(40) : null,
              border: Border.all(
                  color: active ? context.colors.primary : context.hairline,
                  width: 1.5),
            ),
            child: Text(label,
                style: TextStyle(
                    color: fg, fontSize: 13, fontWeight: FontWeight.w700)),
          ),
        );
    Widget icon(IconData i, VoidCallback onTap) => IconButton(
          onPressed: ready ? onTap : null,
          icon: AppIcon(i, color: fg, size: 26),
        );

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
      child: Row(
        children: [
          icon(Icons.flip_rounded, _doFlip),
          icon(Icons.rotate_90_degrees_cw_outlined, _rotate),
          const Spacer(),
          pill('إعادة تعيين', _reset),
          const Spacer(),
          pill('نسبة الأبعاد', () => setState(() => _showRatios = !_showRatios),
              active: _showRatios),
        ],
      ),
    );
  }
}

/// يرسم الصورة بعد التدوير ثم العكس الأفقي داخل مساحة [dims] (بكسل المصدر).
void _paintImage(
    Canvas canvas, ui.Image img, int turns, bool flip, Size dims) {
  canvas.translate(dims.width / 2, dims.height / 2);
  if (flip) canvas.scale(-1, 1);
  canvas.rotate(turns * math.pi / 2);
  canvas.drawImage(
    img,
    Offset(-img.width / 2, -img.height / 2),
    Paint()..filterQuality = FilterQuality.high,
  );
}

class _ImagePainter extends CustomPainter {
  _ImagePainter(this.img, this.turns, this.flip, this.dims);
  final ui.Image img;
  final int turns;
  final bool flip;
  final Size dims;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / dims.width, size.height / dims.height);
    _paintImage(canvas, img, turns, flip, dims);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ImagePainter o) =>
      o.img != img || o.turns != turns || o.flip != flip || o.dims != dims;
}

class _CropPainter extends CustomPainter {
  _CropPainter({
    required this.image,
    required this.crop,
    required this.scrim,
    required this.line,
    required this.grid,
  });
  final Rect image;
  final Rect crop;
  final Color scrim;
  final Color line;
  final bool grid;

  @override
  void paint(Canvas canvas, Size size) {
    // تعتيم خارج منطقة القص
    final dim = Path()
      ..addRect(image)
      ..addRect(crop)
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(dim, Paint()..color = scrim);

    final thin = Paint()
      ..color = line.withAlpha(grid ? 200 : 230)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawRect(crop, thin);

    if (grid) {
      final g = Paint()
        ..color = line.withAlpha(90)
        ..strokeWidth = 1;
      for (var i = 1; i < 3; i++) {
        final x = crop.left + crop.width * i / 3;
        final y = crop.top + crop.height * i / 3;
        canvas.drawLine(Offset(x, crop.top), Offset(x, crop.bottom), g);
        canvas.drawLine(Offset(crop.left, y), Offset(crop.right, y), g);
      }
    }

    // أقواس الزوايا السميكة
    final len = math.min(26.0, crop.shortestSide / 3);
    final p = Paint()
      ..color = line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.5
      ..strokeCap = StrokeCap.square;
    void corner(Offset c, double sx, double sy) {
      canvas.drawPath(
        Path()
          ..moveTo(c.dx, c.dy + sy * len)
          ..lineTo(c.dx, c.dy)
          ..lineTo(c.dx + sx * len, c.dy),
        p,
      );
    }

    corner(crop.topLeft, 1, 1);
    corner(crop.topRight, -1, 1);
    corner(crop.bottomLeft, 1, -1);
    corner(crop.bottomRight, -1, -1);
  }

  @override
  bool shouldRepaint(_CropPainter o) =>
      o.crop != crop ||
      o.image != image ||
      o.scrim != scrim ||
      o.line != line ||
      o.grid != grid;
}
