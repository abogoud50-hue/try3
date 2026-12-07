import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/theme_x.dart';
import '../../../core/utils/arabic_numbers.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../data/models/app_user.dart';
import '../../../core/icons/app_icons.dart';
import '../../../core/widgets/post_content.dart' show showImageViewer;

const kProfileMonths = [
  'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
  'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر',
];

class ProfileCover extends StatelessWidget {
  const ProfileCover({this.url});

  final String? url;

  @override
  Widget build(BuildContext context) {
    final u = url;
    if (u == null || u.isEmpty) return const ProfileCoverPlaceholder();
    return Image.network(
      u,
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) => const ProfileCoverPlaceholder(),
      loadingBuilder: (_, child, progress) => progress == null
          ? child
          : const ProfileCoverPlaceholder(showLabel: false),
    );
  }
}

/// غلاف افتراضي: صورة رصاصية ضبابية مكتوب عليها «لا يوجد غلاف».
class ProfileCoverPlaceholder extends StatelessWidget {
  const ProfileCoverPlaceholder({this.showLabel = true});

  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final base = dark ? const Color(0xFF3B3E42) : const Color(0xFFB8BCC0);
    final light = dark ? const Color(0xFF55595E) : const Color(0xFFD3D6D9);
    final deep = dark ? const Color(0xFF2A2C2F) : const Color(0xFF9EA3A8);

    Widget blob(Alignment al, double size, Color c) => Align(
          alignment: al,
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(color: c, shape: BoxShape.circle),
          ),
        );

    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: base),
        ClipRect(
          child: ImageFiltered(
            imageFilter: ui.ImageFilter.blur(sigmaX: 26, sigmaY: 26),
            child: Stack(
              fit: StackFit.expand,
              children: [
                blob(const Alignment(-0.9, -0.7), 150, light),
                blob(const Alignment(0.8, 0.9), 170, deep),
                blob(const Alignment(0.1, -0.2), 110, light),
              ],
            ),
          ),
        ),
        if (showLabel)
          Center(
            child: Text(
              'لا يوجد غلاف',
              style: TextStyle(
                color: dark ? Colors.white70 : Colors.black54,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
      ],
    );
  }
}

/// عنصر في قائمة الغلاف (بنفس شكل شرائح «معاينة قصتي»).
class CoverMenuItem {
  const CoverMenuItem(this.icon, this.label, this.onTap);
  final IconData icon;
  final String label;
  final VoidCallback onTap;
}

/// قائمة شرائح تظهر عند مكان اللمس مع ضباب خفيف يزول بأي لمسة خارجها.
void showCoverMenu(
  BuildContext context, {
  required Offset center,
  required List<CoverMenuItem> items,
}) {
  showGeneralDialog<void>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: false,
    barrierLabel: 'إغلاق',
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 170),
    pageBuilder: (ctx, _, __) => _CoverMenu(center: center, items: items),
    transitionBuilder: (_, anim, __, child) => FadeTransition(
      opacity: CurvedAnimation(parent: anim, curve: Curves.easeOut),
      child: child,
    ),
  );
}

class _CoverMenu extends StatelessWidget {
  const _CoverMenu({required this.center, required this.items});

  final Offset center;
  final List<CoverMenuItem> items;

  static const double _w = 164;
  static const double _h = 36;
  static const double _gap = 8;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final pad = MediaQuery.paddingOf(context);
    final totalH = items.length * _h + (items.length - 1) * _gap;
    final x = (center.dx - _w / 2).clamp(8.0, size.width - 8 - _w).toDouble();
    final y = (center.dy - totalH / 2)
        .clamp(pad.top + 8, size.height - pad.bottom - 8 - totalH)
        .toDouble();
    final c = context.colors.primary;

    return Stack(
      children: [
        Positioned.fill(
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (_) => Navigator.of(context).pop(),
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 1.6, sigmaY: 1.6),
              child: ColoredBox(color: Colors.black.withAlpha(18)),
            ),
          ),
        ),
        for (var i = 0; i < items.length; i++)
          Positioned(
            left: x,
            top: y + i * (_h + _gap),
            width: _w,
            height: _h,
            child: Material(
              type: MaterialType.transparency,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  Navigator.of(context).pop();
                  items[i].onTap();
                },
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: BoxDecoration(
                    color: context.colors.surface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: c.withAlpha(150)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppIcon(items[i].icon, size: 16, color: c),
                      const SizedBox(width: 7),
                      Flexible(
                        child: Text(
                          items[i].label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.textStyles.labelLarge?.copyWith(
                              color: c,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class ProfileRoundButton extends StatelessWidget {
  const ProfileRoundButton({
    required this.icon,
    required this.onTap,
    this.size = 42,
    this.iconSize,
  });

  final IconData icon;
  final VoidCallback onTap;
  final double size;
  final double? iconSize;

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.black.withOpacity(0.45),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: size,
            height: size,
            child: AppIcon(icon, color: Colors.white, size: iconSize),
          ),
        ),
      );
}

class ProfileInfo extends StatelessWidget {
  const ProfileInfo(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppIcon(icon, size: 18, color: context.muted),
          const SizedBox(width: 5),
          Flexible(
            child: Text(text,
                style: TextStyle(color: context.muted, fontSize: 15)),
          ),
        ],
      );
}

class ProfileCount extends StatelessWidget {
  const ProfileCount(this.value, this.label);

  final int value;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            toArabicDigits(value),
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
          ),
          const SizedBox(width: 4),
          Text(label, style: TextStyle(color: context.muted, fontSize: 16)),
        ],
      );
}

class ProfilePillButton extends StatelessWidget {
  const ProfilePillButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(48),
          shape: const StadiumBorder(),
          foregroundColor: context.colors.onSurface,
          side: BorderSide(color: context.hairline, width: 1.5),
          textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
        ),
        child: Text(label),
      );
}

/// الصورة الشخصية الدائرية؛ تُحاط بحلقة القصة إن وُجدت قصة نشطة.
class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({
    required this.user,
    this.hasStory = false,
    this.seen = false,
    this.onTap,
    this.radius = 44,
  });

  final AppUser user;
  final bool hasStory;
  final bool seen;
  final VoidCallback? onTap;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final bg = Theme.of(context).scaffoldBackgroundColor;
    final ringed = hasStory;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.all(ringed ? 3 : 0),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: ringed && !seen ? AppColors.warm : null,
          border: ringed && seen
              ? Border.all(
                  color: context.colors.onSurface.withAlpha(70), width: 2.5)
              : null,
        ),
        child: Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(shape: BoxShape.circle, color: bg),
          child: UserAvatar(user: user, radius: radius),
        ),
      ),
    );
  }
}

/// ورقة سفلية صغيرة تعرض تفصيل معلومة (ميلاد / انضمام / موقع).
void showProfileInfoSheet(
  BuildContext context, {
  required IconData icon,
  required String title,
  required String detail,
}) {
  showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    builder: (sheetContext) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppIcon(icon, size: 30, color: sheetContext.colors.primary),
            const SizedBox(height: 10),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(color: sheetContext.muted, fontSize: 14),
            ),
            const SizedBox(height: 4),
            Text(
              detail,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
            ),
          ],
        ),
      ),
    ),
  );
}

/// شريحة معلومة صغيرة. إن وُجد [detail] فالضغط عليها يفتح ورقة سفلية بالتفصيل.
class ProfileChip extends StatelessWidget {
  const ProfileChip(this.icon, this.text, {this.detail, this.sheetTitle = ''});

  final IconData icon;
  final String text;
  final String? detail;
  final String sheetTitle;

  @override
  Widget build(BuildContext context) {
    final d = detail;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: d == null
          ? null
          : () => showProfileInfoSheet(
                context,
                icon: icon,
                title: sheetTitle,
                detail: d,
              ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: context.colors.onSurface.withAlpha(14),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppIcon(icon, size: 15, color: context.muted),
            const SizedBox(width: 5),
            Flexible(
              child: Text(text,
                  style: TextStyle(color: context.muted, fontSize: 13)),
            ),
          ],
        ),
      ),
    );
  }
}

/// يبني شرائح (ميلاد، انضمام، موقع) بالترتيب المطلوب: الميلاد قبل الموقع.
List<ProfileChip> buildProfileChips({
  required String location,
  DateTime? birth,
  DateTime? joined,
}) {
  String dm(DateTime d) =>
      '${toArabicDigits(d.day)} ${kProfileMonths[d.month - 1]}';
  String my(DateTime d) =>
      '${kProfileMonths[d.month - 1]} ${toArabicDigits(d.year)}';
  final parts = location.split(RegExp(r'[،,]'));
  final city = parts.first.trim();
  return [
    if (birth != null)
      ProfileChip(
        Icons.cake_outlined,
        dm(birth),
        sheetTitle: 'تاريخ الميلاد',
        detail: 'مواليد سنة ${toArabicDigits(birth.year)}، شهر ${kProfileMonths[birth.month - 1]}',
      ),
    if (joined != null)
      ProfileChip(
        Icons.calendar_month_outlined,
        dm(joined),
        sheetTitle: 'تاريخ الانضمام',
        detail: 'انضم في ${my(joined)}',
      ),
    if (location.trim().isNotEmpty)
      ProfileChip(
        Icons.location_on_outlined,
        city,
        sheetTitle: 'الموقع',
        detail: parts.map((e) => e.trim()).where((e) => e.isNotEmpty).join('، '),
      ),
  ];
}

/// بطاقة تعريف واحدة: النبذة + شرائح المعلومات (كلها في المنتصف).
class ProfileInfoCard extends StatelessWidget {
  const ProfileInfoCard({this.bio = '', this.chips = const []});

  final String bio;
  final List<ProfileChip> chips;

  @override
  Widget build(BuildContext context) {
    if (bio.isEmpty && chips.isEmpty) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (bio.isNotEmpty)
            Text(bio,
                textAlign: TextAlign.center,
                style: context.textStyles.bodyLarge?.copyWith(height: 1.55)),
          if (bio.isNotEmpty && chips.isNotEmpty) const SizedBox(height: 10),
          if (chips.isNotEmpty)
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: chips,
            ),
        ],
      ),
    );
  }
}

/// تبويبان («الكل» و«الصور») على شكل حبّة منزلقة.
class ProfileTabsBar extends StatelessWidget {
  const ProfileTabsBar({required this.index, required this.onChanged});

  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(end: index.toDouble()),
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        builder: (context, pos, _) => SlidingPillBar(
          position: pos,
          onTap: onChanged,
          labels: [
            (_) => const Text('الكل'),
            (_) => const Text('الصور'),
          ],
        ),
      );
}

/// شريط حبّة منزلقة لأي عدد من التبويبات؛ [position] قد يكون كسرياً أثناء
/// التمرير فتتحرك الحبّة مع الإصبع.
class SlidingPillBar extends StatelessWidget {
  const SlidingPillBar({
    super.key,
    required this.position,
    required this.labels,
    required this.onTap,
  });

  final double position;
  final List<WidgetBuilder> labels;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final n = labels.length;
    return Container(
      height: 44,
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: context.colors.onSurface.withAlpha(16),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Stack(
        children: [
          Align(
            alignment: AlignmentDirectional(
                n < 2 ? 0 : -1 + 2 * position / (n - 1), 0),
            child: FractionallySizedBox(
              widthFactor: 1 / n,
              heightFactor: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: context.colors.primary,
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
            ),
          ),
          Row(
            children: [
              for (var i = 0; i < n; i++)
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onTap(i),
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: DefaultTextStyle.merge(
                          style: TextStyle(
                            fontSize: n > 2 ? 13 : 15,
                            fontWeight: FontWeight.w800,
                            color: position.round() == i
                                ? context.colors.onPrimary
                                : context.muted,
                          ),
                          child: Builder(builder: labels[i]),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// تبديل تبويبين بالتمرير الأفقي: المحتوى يتبع الإصبع ثم ينزلق التالي.
class SwipeTabs extends StatefulWidget {
  const SwipeTabs({
    super.key,
    required this.index,
    required this.onChanged,
    required this.children,
  });

  final int index;
  final ValueChanged<int> onChanged;
  final List<Widget> children;

  @override
  State<SwipeTabs> createState() => _SwipeTabsState();
}

class _SwipeTabsState extends State<SwipeTabs> {
  double _drag = 0;
  double _from = 0; // جهة دخول المحتوى الجديد

  /// +1 إن كان التبويب التالي يأتي بالسحب نحو اليمين (واجهة عربية).
  double get _sign =>
      Directionality.of(context) == TextDirection.rtl ? 1 : -1;

  @override
  void didUpdateWidget(SwipeTabs old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index) {
      _from = (widget.index > old.index ? -1 : 1) * _sign;
      _drag = 0;
    }
  }

  void _end(DragEndDetails d) {
    final v = d.primaryVelocity ?? 0;
    final move = v.abs() > 300 ? v : (_drag.abs() > 70 ? _drag : 0.0);
    final next = widget.index + (move * _sign > 0 ? 1 : -1);
    if (move != 0 && next >= 0 && next <= 1) widget.onChanged(next);
    setState(() => _drag = 0);
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragUpdate: (d) => setState(() => _drag += d.delta.dx),
      onHorizontalDragEnd: _end,
      onHorizontalDragCancel: () => setState(() => _drag = 0),
      child: TweenAnimationBuilder<double>(
        key: ValueKey(widget.index),
        tween: Tween(begin: _from, end: 0),
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        builder: (_, t, child) => Transform.translate(
          offset: Offset(t * width + _drag * 0.6, 0),
          child: child,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 320),
          child: Column(children: widget.children),
        ),
      ),
    );
  }
}

/// موزاييك الصور: كتل من ٣ صور (واحدة كبيرة + صغيرتان) يتبدّل جانبها.
class ProfileImagesGrid extends StatelessWidget {
  const ProfileImagesGrid({required this.urls});

  final List<String> urls;

  static const double _g = 6;

  Widget _img(BuildContext context, String url, double w, double h) =>
      GestureDetector(
        onTap: () => showImageViewer(context, url),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            width: w,
            height: h,
            child: Image.network(
              url,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => ColoredBox(
                color: context.hairline,
                child:
                    AppIcon(Icons.broken_image_outlined, color: context.muted),
              ),
              loadingBuilder: (_, child, progress) => progress == null
                  ? child
                  : ColoredBox(color: context.hairline),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      child: LayoutBuilder(builder: (context, box) {
        final u = (box.maxWidth - 2 * _g) / 3;
        final big = 2 * u + _g;
        final rows = <Widget>[];
        var i = 0;
        var block = 0;
        while (i < urls.length) {
          final left = urls.length - i;
          final take = left >= 3 ? 3 : left;
          final bigImg = _img(context, urls[i], big, big);
          final smalls = <Widget>[
            for (var k = 1; k < take; k++) ...[
              if (k > 1) const SizedBox(height: _g),
              _img(context, urls[i + k], u, u),
            ]
          ];
          final small = smalls.isEmpty
              ? null
              : Column(mainAxisAlignment: MainAxisAlignment.start, children: smalls);
          final mirrored = block.isOdd;
          final children = <Widget>[
            if (!mirrored) bigImg else if (small != null) small,
            if (small != null) const SizedBox(width: _g),
            if (!mirrored) ...[if (small != null) small] else bigImg,
          ];
          rows.add(Padding(
            padding: const EdgeInsets.only(bottom: _g),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: children),
          ));
          i += take;
          block++;
        }
        return Column(children: rows);
      }),
    );
  }
}

class ProfileEmpty extends StatelessWidget {
  const ProfileEmpty(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 56),
        child: Center(
          child: Text(text, style: TextStyle(color: context.muted)),
        ),
      );
}

