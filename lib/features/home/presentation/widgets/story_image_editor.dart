import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../../core/icons/app_icons.dart';

const _bgColor = Color(0xFFF2F2F2);
const _accent = Color(0xFFFFB800);
const _ink = Color(0xFF111111);

/// محرر صورة القصة: قص يدوي (مقابض الزوايا والحواف) + نسبة الأبعاد + تدوير
/// 90° + تدوير دقيق بالمسطرة + قلب أفقي/عمودي + تراجع/إعادة.
/// يُرجع PNG جاهزاً للرفع، أو null عند الإلغاء.
Future<Uint8List?> openStoryImageEditor(
    BuildContext context, Uint8List bytes) {
  return Navigator.of(context, rootNavigator: true).push<Uint8List>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => _StoryImageEditor(bytes: bytes),
    ),
  );
}

class _EditState {
  const _EditState({
    required this.crop,
    this.turns = 0,
    this.flipH = false,
    this.flipV = false,
    this.angle = 0,
    this.ratio = 'free',
  });

  final Rect crop;
  final int turns;
  final bool flipH;
  final bool flipV;
  final double angle;
  final String ratio;

  _EditState copyWith({
    Rect? crop,
    int? turns,
    bool? flipH,
    bool? flipV,
    double? angle,
    String? ratio,
  }) =>
      _EditState(
        crop: crop ?? this.crop,
        turns: turns ?? this.turns,
        flipH: flipH ?? this.flipH,
        flipV: flipV ?? this.flipV,
        angle: angle ?? this.angle,
        ratio: ratio ?? this.ratio,
      );

  bool same(_EditState o) =>
      crop == o.crop &&
      turns == o.turns &&
      flipH == o.flipH &&
      flipV == o.flipV &&
      angle == o.angle &&
      ratio == o.ratio;
}

const _ratios = <String, String>{
  'free': 'حر',
  'orig': 'الأصلي',
  '1:1': '١:١',
  '4:5': '٤:٥',
  '3:4': '٣:٤',
  '16:9': '١٦:٩',
  '9:16': '٩:١٦',
};

enum _Handle { none, move, tl, tr, bl, br, l, r, t, b }

class _StoryImageEditor extends StatefulWidget {
  const _StoryImageEditor({required this.bytes});

  final Uint8List bytes;

  @override
  State<_StoryImageEditor> createState() => _StoryImageEditorState();
}

class _StoryImageEditorState extends State<_StoryImageEditor> {
  static const double _minCrop = 56;

  ui.Image? _img;
  bool _failed = false;
  bool _saving = false;

  Size _stage = Size.zero;
  _EditState? _st;
  final List<_EditState> _hist = [];
  int _hi = 0;

  // سحب المقابض
  _Handle _handle = _Handle.none;
  Rect _dragStart = Rect.zero;
  Offset _accum = Offset.zero;
  bool _dragging = false;

  @override
  void initState() {
    super.initState();
    _decode();
  }

  @override
  void dispose() {
    _img?.dispose();
    super.dispose();
  }

  Future<void> _decode() async {
    try {
      final codec = await ui.instantiateImageCodec(widget.bytes);
      final f = await codec.getNextFrame();
      if (!mounted) return;
      setState(() => _img = f.image);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  // ── الهندسة ──
  Size _turnedSize(int turns) {
    final i = _img!;
    final odd = turns.isOdd;
    return Size(odd ? i.height.toDouble() : i.width.toDouble(),
        odd ? i.width.toDouble() : i.height.toDouble());
  }

  /// المستطيل الذي تُعرض فيه الصورة (بعد التدوير 90°) داخل المنصّة.
  Rect _fit(int turns) {
    final b = _turnedSize(turns);
    final k = math.min(_stage.width / b.width, _stage.height / b.height);
    final w = b.width * k;
    final h = b.height * k;
    return Rect.fromCenter(
        center: Offset(_stage.width / 2, _stage.height / 2),
        width: w,
        height: h);
  }

  double? _ratioValue(String key, int turns) {
    switch (key) {
      case 'free':
        return null;
      case 'orig':
        final b = _turnedSize(turns);
        return b.width / b.height;
      case '1:1':
        return 1;
      case '4:5':
        return 4 / 5;
      case '3:4':
        return 3 / 4;
      case '16:9':
        return 16 / 9;
      case '9:16':
        return 9 / 16;
    }
    return null;
  }

  /// أكبر مستطيل بنسبة [ratio] داخل [bounds] متمركز حول [center].
  Rect _fitRatio(Rect bounds, double ratio, Offset center) {
    var w = bounds.width;
    var h = w / ratio;
    if (h > bounds.height) {
      h = bounds.height;
      w = h * ratio;
    }
    final c = Offset(
      center.dx.clamp(bounds.left + w / 2, bounds.right - w / 2),
      center.dy.clamp(bounds.top + h / 2, bounds.bottom - h / 2),
    );
    return Rect.fromCenter(center: c, width: w, height: h);
  }

  // ── التاريخ (تراجع/إعادة) ──
  void _apply(_EditState s, {bool commit = true}) {
    setState(() => _st = s);
    if (commit) _commit();
  }

  void _commit() {
    final s = _st!;
    if (_hist.isNotEmpty && _hist[_hi].same(s)) return;
    _hist.removeRange(_hi + 1, _hist.length);
    _hist.add(s);
    _hi = _hist.length - 1;
    setState(() {});
  }

  void _undo() {
    if (_hi <= 0) return;
    setState(() {
      _hi--;
      _st = _hist[_hi];
    });
  }

  void _redo() {
    if (_hi >= _hist.length - 1) return;
    setState(() {
      _hi++;
      _st = _hist[_hi];
    });
  }

  void _reset() {
    final s = _EditState(crop: _fit(0));
    _apply(s);
  }

  void _rotate90() {
    final cur = _st!;
    final turns = (cur.turns + 1) % 4;
    final fit = _fit(turns);
    final r = _ratioValue(cur.ratio, turns);
    _apply(cur.copyWith(
      turns: turns,
      crop: r == null ? fit : _fitRatio(fit, r, fit.center),
    ));
  }

  void _flipH() => _apply(_st!.copyWith(flipH: !_st!.flipH));
  void _flipV() => _apply(_st!.copyWith(flipV: !_st!.flipV));

  Future<void> _pickRatio() async {
    final cur = _st!;
    final k = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      backgroundColor: _bgColor,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            alignment: WrapAlignment.center,
            children: [
              for (final e in _ratios.entries)
                ChoiceChip(
                  label: Text(e.value),
                  selected: cur.ratio == e.key,
                  selectedColor: _accent,
                  onSelected: (_) => Navigator.pop(ctx, e.key),
                ),
            ],
          ),
        ),
      ),
    );
    if (k == null || !mounted) return;
    final fit = _fit(cur.turns);
    final r = _ratioValue(k, cur.turns);
    _apply(cur.copyWith(
      ratio: k,
      crop: r == null ? cur.crop : _fitRatio(fit, r, cur.crop.center),
    ));
  }

  // ── سحب مقابض القص ──
  _Handle _hit(Offset p, Rect r, bool locked) {
    const c = 30.0;
    const e = 22.0;
    bool near(Offset a) => (p - a).distance <= c;
    if (near(r.topLeft)) return _Handle.tl;
    if (near(r.topRight)) return _Handle.tr;
    if (near(r.bottomLeft)) return _Handle.bl;
    if (near(r.bottomRight)) return _Handle.br;
    if (!locked) {
      final inX = p.dx > r.left && p.dx < r.right;
      final inY = p.dy > r.top && p.dy < r.bottom;
      if (inX && (p.dy - r.top).abs() <= e) return _Handle.t;
      if (inX && (p.dy - r.bottom).abs() <= e) return _Handle.b;
      if (inY && (p.dx - r.left).abs() <= e) return _Handle.l;
      if (inY && (p.dx - r.right).abs() <= e) return _Handle.r;
    }
    if (r.inflate(8).contains(p)) return _Handle.move;
    return _Handle.none;
  }

  void _panStart(DragStartDetails d) {
    final s = _st!;
    _handle = _hit(d.localPosition, s.crop, s.ratio != 'free');
    _dragStart = s.crop;
    _accum = Offset.zero;
    setState(() => _dragging = _handle != _Handle.none);
  }

  void _panUpdate(DragUpdateDetails d) {
    if (_handle == _Handle.none) return;
    _accum += d.delta;
    final s = _st!;
    final bounds = _fit(s.turns);
    final r = _ratioValue(s.ratio, s.turns);
    final rect = _resize(_dragStart, _handle, _accum, bounds, r);
    setState(() => _st = s.copyWith(crop: rect));
  }

  void _panEnd([Object? _]) {
    _handle = _Handle.none;
    _dragging = false;
    _commit();
  }

  Rect _resize(Rect r0, _Handle h, Offset d, Rect bounds, double? ratio) {
    if (h == _Handle.move) {
      final dx = d.dx.clamp(bounds.left - r0.left, bounds.right - r0.right);
      final dy = d.dy.clamp(bounds.top - r0.top, bounds.bottom - r0.bottom);
      return r0.shift(Offset(dx, dy));
    }

    final corner = h == _Handle.tl ||
        h == _Handle.tr ||
        h == _Handle.bl ||
        h == _Handle.br;

    if (ratio != null && corner) {
      // الزاوية المقابلة ثابتة، والنسبة مقفلة
      final fixed = switch (h) {
        _Handle.tl => r0.bottomRight,
        _Handle.tr => r0.bottomLeft,
        _Handle.bl => r0.topRight,
        _ => r0.topLeft,
      };
      final moving = switch (h) {
        _Handle.tl => r0.topLeft,
        _Handle.tr => r0.topRight,
        _Handle.bl => r0.bottomLeft,
        _ => r0.bottomRight,
      };
      final sx = moving.dx < fixed.dx ? -1.0 : 1.0;
      final sy = moving.dy < fixed.dy ? -1.0 : 1.0;
      final target = moving + d;
      var w = ((target.dx - fixed.dx) * sx).clamp(_minCrop, double.infinity);
      var hh = ((target.dy - fixed.dy) * sy).clamp(_minCrop, double.infinity);
      if (w / hh > ratio) {
        w = hh * ratio;
      } else {
        hh = w / ratio;
      }
      final maxW = sx > 0 ? bounds.right - fixed.dx : fixed.dx - bounds.left;
      final maxH = sy > 0 ? bounds.bottom - fixed.dy : fixed.dy - bounds.top;
      final k = math.min(1.0, math.min(maxW / w, maxH / hh));
      w *= k;
      hh *= k;
      final m = Offset(fixed.dx + sx * w, fixed.dy + sy * hh);
      return Rect.fromPoints(fixed, m);
    }

    var l = r0.left, t = r0.top, rt = r0.right, b = r0.bottom;
    if (h == _Handle.tl || h == _Handle.l || h == _Handle.bl) l += d.dx;
    if (h == _Handle.tr || h == _Handle.r || h == _Handle.br) rt += d.dx;
    if (h == _Handle.tl || h == _Handle.t || h == _Handle.tr) t += d.dy;
    if (h == _Handle.bl || h == _Handle.b || h == _Handle.br) b += d.dy;
    l = l.clamp(bounds.left, rt - _minCrop);
    rt = rt.clamp(l + _minCrop, bounds.right);
    t = t.clamp(bounds.top, b - _minCrop);
    b = b.clamp(t + _minCrop, bounds.bottom);
    return Rect.fromLTRB(l, t, rt, b);
  }

  // ── الرسم والتصدير ──
  static void _draw(Canvas canvas, ui.Image img, _EditState s, Rect fit) {
    final odd = s.turns.isOdd;
    final bw = odd ? img.height.toDouble() : img.width.toDouble();
    final k = fit.width / bw;
    canvas.save();
    canvas.translate(fit.center.dx, fit.center.dy);
    canvas.rotate(s.angle * math.pi / 180);
    canvas.scale(s.flipH ? -1.0 : 1.0, s.flipV ? -1.0 : 1.0);
    canvas.rotate(s.turns * math.pi / 2);
    canvas.scale(k);
    canvas.drawImage(img, Offset(-img.width / 2, -img.height / 2),
        Paint()..filterQuality = FilterQuality.high);
    canvas.restore();
  }

  Future<void> _save() async {
    final img = _img;
    final s = _st;
    if (img == null || s == null || _saving) return;
    setState(() => _saving = true);
    try {
      final fit = _fit(s.turns);
      final perLogical = img.width / (s.turns.isOdd ? fit.height : fit.width);
      var scaleOut = perLogical;
      final maxSide = math.max(s.crop.width, s.crop.height) * scaleOut;
      if (maxSide > 1600) scaleOut *= 1600 / maxSide;
      final w = (s.crop.width * scaleOut).round().clamp(1, 4096);
      final h = (s.crop.height * scaleOut).round().clamp(1, 4096);

      final rec = ui.PictureRecorder();
      final canvas = Canvas(rec);
      canvas.scale(scaleOut);
      canvas.translate(-s.crop.left, -s.crop.top);
      _draw(canvas, img, s, fit);
      final out = await rec.endRecording().toImage(w, h);
      final data = await out.toByteData(format: ui.ImageByteFormat.png);
      out.dispose();
      if (!mounted) return;
      if (data == null) {
        setState(() => _saving = false);
        return;
      }
      Navigator.of(context).pop(data.buffer.asUint8List());
    } catch (_) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('تعذّر حفظ الصورة')));
      }
    }
  }

  // ── الواجهة ──
  @override
  Widget build(BuildContext context) {
    return Theme(
      data: Theme.of(context).copyWith(brightness: Brightness.light),
      child: Scaffold(
        backgroundColor: _bgColor,
        body: SafeArea(
          child: _failed
              ? const Center(child: Text('تعذّر فتح الصورة'))
              : _img == null
                  ? const Center(child: CircularProgressIndicator())
                  : Column(
                      children: [
                        _topBar(),
                        Expanded(child: _stageView()),
                        _controls(),
                      ],
                    ),
        ),
      ),
    );
  }

  Widget _topBar() {
    final canUndo = _hi > 0;
    final canRedo = _hi < _hist.length - 1;
    Color c(bool on) => on ? _ink : Colors.black26;
    return SizedBox(
      height: 56,
      child: Row(
        children: [
          IconButton(
            icon: const AppIcon(Icons.close_rounded, color: _ink, size: 28),
            onPressed: _saving ? null : () => Navigator.of(context).pop(),
          ),
          Container(width: 1, height: 22, color: Colors.black12),
          IconButton(
            icon: AppIcon(Icons.undo_rounded, color: c(canUndo)),
            onPressed: canUndo ? _undo : null,
          ),
          IconButton(
            icon: AppIcon(Icons.redo_rounded, color: c(canRedo)),
            onPressed: canRedo ? _redo : null,
          ),
          const Spacer(),
          _saving
              ? const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 22),
                  child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2)),
                )
              : TextButton(
                  onPressed: _save,
                  child: const Text('حفظ',
                      style: TextStyle(
                          color: _ink,
                          fontSize: 17,
                          fontWeight: FontWeight.w700)),
                ),
        ],
      ),
    );
  }

  Widget _stageView() {
    return LayoutBuilder(builder: (context, cons) {
      const pad = 22.0;
      final stage = Size(math.max(10, cons.maxWidth - pad * 2),
          math.max(10, cons.maxHeight - pad * 2));
      if (_st == null || _stage != stage) {
        final firstTime = _st == null;
        _stage = stage;
        if (firstTime) {
          _st = _EditState(crop: _fit(0));
          _hist
            ..clear()
            ..add(_st!);
          _hi = 0;
        } else {
          // تغيّر الحجم (دوران الجهاز…): نعيد القص كاملاً
          _st = _st!.copyWith(crop: _fit(_st!.turns));
        }
      }
      final s = _st!;
      return Padding(
        padding: const EdgeInsets.all(pad),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanStart: _panStart,
          onPanUpdate: _panUpdate,
          onPanEnd: _panEnd,
          onPanCancel: _panEnd,
          child: CustomPaint(
            size: stage,
            painter: _StagePainter(
              img: _img!,
              st: s,
              fit: _fit(s.turns),
              grid: _dragging,
            ),
          ),
        ),
      );
    });
  }

  Widget _controls() {
    final s = _st;
    if (s == null) return const SizedBox.shrink();

    Widget chip(IconData icon, String label, VoidCallback onTap,
            {bool selected = false}) =>
        GestureDetector(
          onTap: onTap,
          child: Container(
            width: 104,
            height: 74,
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
            decoration: BoxDecoration(
              color: selected ? _accent : const Color(0xFFE4E4E4),
              borderRadius: BorderRadius.circular(22),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppIcon(icon, size: 24, color: _ink),
                const Spacer(),
                Text(label,
                    style: const TextStyle(
                        color: _ink,
                        fontSize: 13,
                        fontWeight: FontWeight.w600)),
              ],
            ),
          ),
        );

    Widget pill(String label, VoidCallback onTap) => OutlinedButton(
          style: OutlinedButton.styleFrom(
            foregroundColor: _ink,
            side: const BorderSide(color: Colors.black26, width: 1.5),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18)),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            minimumSize: const Size(0, 38),
          ),
          onPressed: onTap,
          child: Text(label, style: const TextStyle(fontSize: 13)),
        );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              IconButton(
                tooltip: 'قلب',
                icon: const AppIcon(Icons.flip_rounded, color: _ink),
                onPressed: _flipH,
              ),
              IconButton(
                tooltip: 'تدوير 90°',
                icon: const AppIcon(Icons.rotate_90_degrees_cw_rounded,
                    color: _ink),
                onPressed: _rotate90,
              ),
              const Spacer(),
              pill('إعادة تعيين', _reset),
              const SizedBox(width: 10),
              pill('نسبة الأبعاد', _pickRatio),
            ],
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 74,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            children: [
              chip(Icons.crop_rotate_rounded, 'تدوير', () {}, selected: true),
              const SizedBox(width: 10),
              chip(Icons.flip_rounded, 'قلب أفقي', _flipH),
              const SizedBox(width: 10),
              chip(Icons.flip_rounded, 'قلب عمودي', _flipV),
            ],
          ),
        ),
        const SizedBox(height: 8),
        _Ruler(
          angle: s.angle,
          onChanged: (v) => setState(() => _st = s.copyWith(angle: v)),
          onEnd: _commit,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 6, 18, 14),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 22, vertical: 8),
              decoration: BoxDecoration(
                  color: _accent, borderRadius: BorderRadius.circular(16)),
              child: const Text('قص',
                  style: TextStyle(
                      color: _ink,
                      fontSize: 15,
                      fontWeight: FontWeight.w700)),
            ),
          ),
        ),
      ],
    );
  }
}

class _StagePainter extends CustomPainter {
  _StagePainter({
    required this.img,
    required this.st,
    required this.fit,
    required this.grid,
  });

  final ui.Image img;
  final _EditState st;
  final Rect fit;
  final bool grid;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    _StoryImageEditorState._draw(canvas, img, st, fit);
    canvas.restore();

    final crop = st.crop;
    // تعتيم خارج القص
    final dim = Path.combine(
      PathOperation.difference,
      Path()..addRect(Offset.zero & size),
      Path()..addRect(crop),
    );
    canvas.drawPath(dim, Paint()..color = const Color(0xB3F2F2F2));

    // الإطار
    canvas.drawRect(
        crop,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..color = _ink);

    // شبكة الأثلاث أثناء السحب
    if (grid) {
      final p = Paint()
        ..strokeWidth = 0.8
        ..color = Colors.black38;
      for (var i = 1; i < 3; i++) {
        final x = crop.left + crop.width * i / 3;
        final y = crop.top + crop.height * i / 3;
        canvas.drawLine(Offset(x, crop.top), Offset(x, crop.bottom), p);
        canvas.drawLine(Offset(crop.left, y), Offset(crop.right, y), p);
      }
    }

    // زوايا سميكة
    final cp = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.square
      ..color = _ink;
    const L = 24.0;
    void corner(Offset o, double sx, double sy) {
      canvas.drawLine(o, o + Offset(sx * L, 0), cp);
      canvas.drawLine(o, o + Offset(0, sy * L), cp);
    }

    corner(crop.topLeft, 1, 1);
    corner(crop.topRight, -1, 1);
    corner(crop.bottomLeft, 1, -1);
    corner(crop.bottomRight, -1, -1);
  }

  @override
  bool shouldRepaint(_StagePainter old) => true;
}

/// مسطرة التدوير الدقيق (-45° .. 45°).
class _Ruler extends StatelessWidget {
  const _Ruler({
    required this.angle,
    required this.onChanged,
    required this.onEnd,
  });

  final double angle;
  final ValueChanged<double> onChanged;
  final VoidCallback onEnd;

  static const double _px = 9; // بكسل لكل درجة

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragUpdate: (d) =>
          onChanged((angle - d.delta.dx / _px).clamp(-45.0, 45.0)),
      onHorizontalDragEnd: (_) => onEnd(),
      onHorizontalDragCancel: onEnd,
      child: SizedBox(
        height: 52,
        width: double.infinity,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned.fill(
              child: CustomPaint(painter: _RulerPainter(angle, _px)),
            ),
            Positioned(
              top: 0,
              child: Text('${angle.round()}°',
                  style: const TextStyle(
                      color: Colors.black54,
                      fontSize: 11,
                      fontWeight: FontWeight.w600)),
            ),
          ],
        ),
      ),
    );
  }
}

class _RulerPainter extends CustomPainter {
  _RulerPainter(this.angle, this.px);

  final double angle;
  final double px;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final base = size.height - 6;
    for (var v = -45; v <= 45; v++) {
      final x = cx + (v - angle) * px;
      if (x < 0 || x > size.width) continue;
      final major = v % 5 == 0;
      final fade = (1 - ((x - cx).abs() / cx)).clamp(0.15, 1.0);
      canvas.drawLine(
        Offset(x, base),
        Offset(x, base - (major ? 20 : 13)),
        Paint()
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round
          ..color = Colors.black.withAlpha((120 * fade).round()),
      );
    }
    canvas.drawLine(
      Offset(cx, base + 3),
      Offset(cx, base - 26),
      Paint()
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round
        ..color = _accent,
    );
  }

  @override
  bool shouldRepaint(_RulerPainter old) => old.angle != angle;
}
