import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/widgets/app_fog.dart';
import '../../home/presentation/widgets/comment_options_menu.dart';

const double _chipH = 30;
const double _chipGap = 6;

/// قائمة تركيز لصورة الملف والغلاف: ضباب على كل الشاشة عدا العنصر المركَّز
/// عليه (يبقى حيّاً وواضحاً)، وشرائح بنفس هوية قائمة تعديل القصة مصفوفة
/// عمودياً في مكان واحد.
///
/// يُفتح بنقرة (تبقى مفتوحة حتى لمسة)، أو بضغط مطوّل ثم سحب وإفلات: يمرَّر
/// [move] و[release] من إيماءة الضغط المطوّل. التحديد بالسحب بالموضع العمودي
/// فقط، فلا يهم أن يكون الإصبع يمين الشرائح أو يسارها.
class FocusMenu {
  FocusMenu._(this._items, this._rects, this._entry);

  final List<OptionItem> _items;
  final List<Rect> _rects;
  final OverlayEntry _entry;
  final _hot = ValueNotifier<int?>(null);
  bool _closed = false;
  int? _ptr;
  Offset _downAt = Offset.zero;
  bool _dragged = false;

  /// [origin] يعيد الزاوية العلوية اليسرى للشرائح بعد معرفة عرضها وارتفاعها
  /// الكلي، ثم تُحصر داخل الشاشة.
  static FocusMenu open(
    BuildContext context, {
    required Rect focus,
    required double radius,
    required List<OptionItem> items,
    required Offset Function(double chipW, double totalH) origin,
  }) {
    final mq = MediaQuery.of(context);
    final w = optionChipWidth(context, items);
    final totalH = items.length * _chipH + (items.length - 1) * _chipGap;
    final o = origin(w, totalH);
    final x = o.dx.clamp(8.0, mq.size.width - 8 - w).toDouble();
    final y = o.dy
        .clamp(mq.padding.top + 8, mq.size.height - mq.padding.bottom - 8 - totalH)
        .toDouble();
    final rects = [
      for (var i = 0; i < items.length; i++)
        Rect.fromLTWH(x, y + i * (_chipH + _chipGap), w, _chipH),
    ];

    late final FocusMenu menu;
    final entry = OverlayEntry(builder: (ctx) => menu._build(ctx, focus, radius));
    menu = FocusMenu._(items, rects, entry);
    Overlay.of(context, rootOverlay: true).insert(entry);
    HapticFeedback.mediumImpact();
    return menu;
  }

  bool get isOpen => !_closed;

  void close() {
    if (_closed) return;
    _closed = true;
    _entry.remove();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _entry.dispose();
      _hot.dispose();
    });
  }

  void _select(int i) {
    final item = _items[i];
    close();
    HapticFeedback.selectionClick();
    item.onTap();
  }

  void _setHot(int? n) {
    if (_closed || n == _hot.value) return;
    _hot.value = n;
    if (n != null) HapticFeedback.selectionClick();
  }

  int? _indexAt(Offset p, {required bool verticalOnly}) {
    for (var i = 0; i < _rects.length; i++) {
      final r = _rects[i];
      final hit = verticalOnly
          ? p.dy >= r.top - _chipGap / 2 && p.dy <= r.bottom + _chipGap / 2
          : r.inflate(4).contains(p);
      if (hit) return i;
    }
    return null;
  }

  /// من إيماءة الضغط المطوّل التي فتحت القائمة.
  void move(Offset p) => _setHot(_indexAt(p, verticalOnly: true));

  /// إفلات الضغط المطوّل: يختار الخيار المحدَّد، وإلا تبقى القائمة مفتوحة.
  void release() {
    final i = _hot.value;
    if (i != null && !_closed) _select(i);
  }

  void _onDown(PointerDownEvent e) {
    if (_ptr != null) return;
    _ptr = e.pointer;
    _downAt = e.position;
    _dragged = false;
    _setHot(_indexAt(e.position, verticalOnly: false));
  }

  void _onMove(PointerMoveEvent e) {
    if (e.pointer != _ptr) return;
    if (!_dragged && (e.position - _downAt).distance > kTouchSlop) {
      _dragged = true;
    }
    if (_dragged) _setHot(_indexAt(e.position, verticalOnly: true));
  }

  void _onUp(PointerUpEvent e) {
    if (e.pointer != _ptr) return;
    _ptr = null;
    final i = _hot.value;
    if (i != null) {
      _select(i);
    } else {
      close();
    }
  }

  void _onCancel(PointerCancelEvent e) {
    if (e.pointer != _ptr) return;
    _ptr = null;
    _setHot(null);
  }

  Widget _build(BuildContext context, Rect focus, double radius) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _onDown,
      onPointerMove: _onMove,
      onPointerUp: _onUp,
      onPointerCancel: _onCancel,
      child: Material(
        type: MaterialType.transparency,
        child: Stack(
          children: [
            Positioned.fill(
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 180),
                builder: (_, t, __) => AppFogHoles(
                  t: t,
                  holes: [
                    RRect.fromRectAndRadius(
                        focus, Radius.circular(radius.clamp(0, 999)))
                  ],
                ),
              ),
            ),
            for (var i = 0; i < _items.length; i++)
              Positioned.fromRect(
                rect: _rects[i],
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: Duration(milliseconds: 170 + i * 40),
                  curve: Curves.easeOutBack,
                  builder: (_, t, child) => Opacity(
                    opacity: t.clamp(0.0, 1.0).toDouble(),
                    child: Transform.scale(scale: 0.85 + 0.15 * t, child: child),
                  ),
                  child: ValueListenableBuilder<int?>(
                    valueListenable: _hot,
                    builder: (_, h, __) => AnimatedScale(
                      scale: h == i ? 1.08 : 1.0,
                      duration: const Duration(milliseconds: 120),
                      curve: Curves.easeOut,
                      child: IgnorePointer(
                        child: OptionChip(
                            item: _items[i], hot: h == i, onTap: () {}),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// نقطة بداية الشرائح على جهة «البداية» بجانب الصورة الشخصية (اليمين في
/// العربية): مقابل أزرار خيارات الملف التي في جهة «النهاية».
double startSideLeft(BuildContext context, double avatarCenterX,
    double avatarHalf, double chipW) {
  final rtl = Directionality.of(context) == TextDirection.rtl;
  return rtl
      ? avatarCenterX + avatarHalf + 10
      : avatarCenterX - avatarHalf - 10 - chipW;
}

/// موضع خيارات الصورة الشخصية: بجانبها بمسافة مريحة، وإن لم يتسع الجانب
/// (شاشة ضيقة أو نص طويل) تنزل تحتها بدل أن تغطيها.
Offset avatarMenuOrigin(
    BuildContext context, Rect avatar, double chipW, double totalH) {
  const want = 24.0, least = 14.0;
  final screen = MediaQuery.sizeOf(context).width;
  final rtl = Directionality.of(context) == TextDirection.rtl;
  final room =
      (rtl ? screen - avatar.right : avatar.left) - chipW - 8;
  if (room < least) {
    return Offset(avatar.center.dx - chipW / 2, avatar.bottom + 16);
  }
  final gap = room < want ? room : want;
  return Offset(rtl ? avatar.right + gap : avatar.left - gap - chipW,
      avatar.center.dy - totalH / 2);
}
