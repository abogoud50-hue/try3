import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../app_studio.dart';
import '../../../core/config/features.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/theme_x.dart';
import '../../../core/utils/arabic_numbers.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../data/models/app_user.dart';
import '../../../core/icons/app_icons.dart';
import '../../../core/widgets/post_content.dart' show showImageViewer;
import '../../../core/widgets/app_fog.dart';
import '../../../core/widgets/elastic.dart';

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
            child: const AppFog(),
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
                    borderRadius: BorderRadius.circular(dsM),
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
    this.size,
    this.iconSize,
  });

  final IconData icon;
  final VoidCallback onTap;

  /// null = الحجم من الاستوديو ← «الملف الشخصي».
  final double? size;
  final double? iconSize;

  @override
  Widget build(BuildContext context) => StudioBuilder(builder: (context, cfg) {
        final cs = context.colors;
        final (bg, fg) = switch (cfg.str('pfBtnStyle')) {
          'theme' => (cs.primary, cs.onPrimary),
          'light' => (Colors.white.withOpacity(0.88), Colors.black87),
          _ => (Colors.black.withOpacity(0.45), Colors.white),
        };
        final d = size ?? cfg.dbl('pfBtnSize');
        return Material(
          color: bg,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(
              width: d,
              height: d,
              child: AppIcon(icon,
                  color: fg, size: iconSize ?? cfg.dbl('pfBtnIconSize')),
            ),
          ),
        );
      });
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
  Widget build(BuildContext context) => StudioBuilder(builder: (context, cfg) {
        final size = cfg.dbl('pfCountSize');
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              toArabicDigits(value),
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: size),
            ),
            const SizedBox(width: 4),
            Text(label, style: TextStyle(color: context.muted, fontSize: size)),
          ],
        );
      });
}

class ProfilePillButton extends StatelessWidget {
  const ProfilePillButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => StudioBuilder(
        builder: (context, cfg) => OutlinedButton(
          onPressed: onTap,
          style: OutlinedButton.styleFrom(
            minimumSize: Size.fromHeight(cfg.dbl('pfActionHeight')),
            shape: const StadiumBorder(),
            foregroundColor: context.colors.onSurface,
            side: BorderSide(color: context.hairline, width: 1.5),
            textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
          ),
          child: Text(label),
        ),
      );
}

/// الصورة الشخصية الدائرية؛ تُحاط بحلقة القصة إن وُجدت قصة نشطة.
/// ظهور الحلقة وتحوّلها إلى «مشاهَدة» وتبديل الصورة كلها بحركة ناعمة،
/// وعند اللمس تنكمش الصورة قليلاً.
class ProfileAvatar extends StatefulWidget {
  const ProfileAvatar({
    required this.user,
    this.hasStory = false,
    this.seen = false,
    this.onTap,
    this.radius = 44,
    this.ring = 4,
  });

  final AppUser user;
  final bool hasStory;
  final bool seen;
  final VoidCallback? onTap;
  final double radius;

  /// سماكة الحلقة (لون الخلفية) حول الصورة.
  final double ring;

  @override
  State<ProfileAvatar> createState() => _ProfileAvatarState();
}

class _ProfileAvatarState extends State<ProfileAvatar> {
  bool _down = false;

  void _press(bool v) {
    if (_down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final bg = Theme.of(context).scaffoldBackgroundColor;
    final ringed = w.hasStory;
    const dur = Duration(milliseconds: 420);
    return GestureDetector(
      onTap: w.onTap,
      onTapDown: (_) => _press(w.onTap != null),
      onTapUp: (_) => _press(false),
      onTapCancel: () => _press(false),
      child: AnimatedScale(
        scale: _down ? 0.94 : 1,
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOut,
        child: AnimatedContainer(
          duration: dur,
          curve: Curves.easeOutCubic,
          padding: EdgeInsets.all(ringed ? 3 : 0),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: ringed && !w.seen ? context.brand : null,
            border: ringed && w.seen
                ? Border.all(
                    color: context.colors.onSurface.withAlpha(70), width: 2.5)
                : null,
          ),
          child: AnimatedContainer(
            duration: dur,
            curve: Curves.easeOutCubic,
            padding: EdgeInsets.all(w.ring),
            decoration: BoxDecoration(shape: BoxShape.circle, color: bg),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 320),
              switchInCurve: Curves.easeOut,
              switchOutCurve: Curves.easeIn,
              child: KeyedSubtree(
                key: ValueKey('${w.user.id}|${w.user.avatarUrl}'),
                child: UserAvatar(user: w.user, radius: w.radius),
              ),
            ),
          ),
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
      child: StudioBuilder(builder: (context, cfg) {
        final size = cfg.dbl('pfChipSize');
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: context.colors.onSurface.withAlpha(14),
            borderRadius: BorderRadius.circular(dsL),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppIcon(icon, size: size + 2, color: context.muted),
              const SizedBox(width: 5),
              Flexible(
                child: Text(text,
                    style: TextStyle(color: context.muted, fontSize: size)),
              ),
            ],
          ),
        );
      }),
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
  final cfg = AppStudio.config.value;
  if (!cfg.flag('pfShowChips')) return const [];
  return [
    if (birth != null && cfg.flag('pfShowBirth'))
      ProfileChip(
        Icons.cake_outlined,
        dm(birth),
        sheetTitle: 'تاريخ الميلاد',
        detail: 'مواليد سنة ${toArabicDigits(birth.year)}، شهر ${kProfileMonths[birth.month - 1]}',
      ),
    if (joined != null && cfg.flag('pfShowJoined'))
      ProfileChip(
        Icons.calendar_month_outlined,
        dm(joined),
        sheetTitle: 'تاريخ الانضمام',
        detail: 'انضم في ${my(joined)}',
      ),
    if (location.trim().isNotEmpty && cfg.flag('pfShowLocation'))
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
  Widget build(BuildContext context) => StudioBuilder(builder: _body);

  Widget _body(BuildContext context, AppCfg cfg) {
    final showBio = cfg.flag('pfShowBio') && bio.isNotEmpty;
    if (!showBio && chips.isEmpty) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (showBio)
            Text(bio,
                textAlign: TextAlign.center,
                style: context.textStyles.bodyLarge
                    ?.copyWith(height: 1.55, fontSize: cfg.dbl('pfBioSize'))),
          if (showBio && chips.isNotEmpty) const SizedBox(height: 10),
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

/// عدد تبويبات الملف الشخصي حسب الاستوديو (منشورات فقط، أو منشورات + صور).
int profileTabCount() {
  final c = AppStudio.config.value;
  return c.flag('pfShowTabs') && c.flag('pfTabImages') ? 2 : 1;
}

/// التبويب الفعلي: إن أُخفي تبويب الصور يعود الجميع إلى «الكل».
int effectiveProfileTab(int tab) => profileTabCount() == 1 ? 0 : tab;

/// تبويبان («الكل» و«الصور») على شكل الحبّة المطاطية.
class ProfileTabsBar extends StatelessWidget {
  const ProfileTabsBar({required this.index, required this.onChanged});

  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => StudioBuilder(builder: (context, cfg) {
        if (profileTabCount() < 2) return const SizedBox.shrink();
        return ElasticTabsBar(
          index: index,
          onChanged: onChanged,
          pillWidth: cfg.dbl('pfTabsPillWidth'),
          height: cfg.dbl('pfTabsHeight'),
          track: cfg.flag('pfTabsTrack'),
          labels: [
            Text(cfg.str('pfTabAllLabel')),
            Text(cfg.str('pfTabImagesLabel')),
          ],
        );
      });
}

/// تبديل تبويبين بالتمرير الأفقي: المحتوى ثابت في مكانه.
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

  void _end(DragEndDetails d) {
    final v = d.primaryVelocity ?? 0;
    final move = v.abs() > 300 ? v : (_drag.abs() > 70 ? _drag : 0.0);
    _drag = 0;
    if (move == 0) return;
    final sign = Directionality.of(context) == TextDirection.rtl ? 1 : -1;
    final n = profileTabCount();
    if (n < 2) return;
    // بعد آخر تبويب نعود إلى الأول.
    widget.onChanged((widget.index + (move * sign > 0 ? 1 : -1)) % n);
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: (_) => _drag = 0,
        onHorizontalDragUpdate: (d) => _drag += d.delta.dx,
        onHorizontalDragEnd: _end,
        child: ConstrainedBox(
          // ارتفاع أدنى بحجم الشاشة كي لا يقفز التمرير عند التبديل.
          constraints:
              BoxConstraints(minHeight: MediaQuery.sizeOf(context).height),
          child: Column(children: widget.children),
        ),
      );
}

/// موزاييك الصور: كتل من ٣ صور (واحدة كبيرة + صغيرتان) يتبدّل جانبها.
class ProfileImagesGrid extends StatelessWidget {
  const ProfileImagesGrid({required this.urls});

  final List<String> urls;

  Widget _img(BuildContext context, String url, double w, double h,
          double radius) =>
      GestureDetector(
        onTap: () => showImageViewer(context, url),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius),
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
  Widget build(BuildContext context) => StudioBuilder(builder: _body);

  Widget _body(BuildContext context, AppCfg cfg) {
    final gap = cfg.dbl('pfGridGap');
    final r = cfg.dbl('pfGridRadius');
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      child: LayoutBuilder(builder: (context, box) {
        final u = (box.maxWidth - 2 * gap) / 3;
        final big = 2 * u + gap;
        final rows = <Widget>[];
        var i = 0;
        var block = 0;
        while (i < urls.length) {
          final left = urls.length - i;
          final take = left >= 3 ? 3 : left;
          final bigImg = _img(context, urls[i], big, big, r);
          final smalls = <Widget>[
            for (var k = 1; k < take; k++) ...[
              if (k > 1) SizedBox(height: gap),
              _img(context, urls[i + k], u, u, r),
            ]
          ];
          final small = smalls.isEmpty
              ? null
              : Column(mainAxisAlignment: MainAxisAlignment.start, children: smalls);
          final mirrored = block.isOdd;
          final children = <Widget>[
            if (!mirrored) bigImg else if (small != null) small,
            if (small != null) SizedBox(width: gap),
            if (!mirrored) ...[if (small != null) small] else bigImg,
          ];
          rows.add(Padding(
            padding: EdgeInsets.only(bottom: gap),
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


/// كتلة الغلاف + الأزرار + الصورة الدائرية. يستعملها ملفي وملف الآخرين
/// ومعاينة الاستوديو بالكود نفسه، فتتطابق دائماً.
class ProfileHeaderStack extends StatelessWidget {
  const ProfileHeaderStack({
    super.key,
    required this.user,
    this.coverUrl,
    this.hasStory = false,
    this.seen = false,
    this.onAvatarTap,
    this.onCoverTapUp,
    this.onCoverLongPress,
    this.coverBusy = false,
    this.startButtons = const [],
    this.endButtons = const [],
    this.topPad = 0,
    this.scroll,
  });

  /// عند تمريره يتقلّص الغلاف ويصغر معه الأفاتار كلما نزلت الصفحة.
  final ScrollController? scroll;

  final AppUser user;
  final String? coverUrl;
  final bool hasStory, seen, coverBusy;
  final VoidCallback? onAvatarTap;
  final void Function(TapUpDetails)? onCoverTapUp;
  final void Function(LongPressStartDetails)? onCoverLongPress;
  final List<Widget> startButtons, endButtons;
  final double topPad;

  /// المسافة التي تدخلها الصورة تحت الغلاف، ليبدأ الاسم بعدها مباشرة.
  static double overhang(AppCfg c) =>
      (c.dbl('pfAvatarRadius') + c.dbl('pfAvatarRing')) * 2 * 0.54;

  /// الفراغ الواجب وضعه تحت هذه الكتلة.
  static double gapBelow(AppCfg c) => overhang(c) + 8;

  @override
  Widget build(BuildContext context) => StudioBuilder(builder: (context, c) {
        final s = scroll;
        if (s == null) return _stack(context, c, 0);
        return AnimatedBuilder(
          animation: s,
          builder: (context, _) {
            final off = s.hasClients ? s.position.pixels : 0.0;
            final t = (off / (c.dbl('pfCoverHeight') * 0.9))
                .clamp(0.0, 1.0)
                .toDouble();
            return _stack(context, c, t);
          },
        );
      });

  Widget _stack(BuildContext context, AppCfg c, double t) {
        final coverH = c.dbl('pfCoverHeight');
        // يتقلّص الغلاف بنسبة 38٪ ويضيق جانباه وتزداد استدارته مع التمرير.
        final curH = coverH * (1 - 0.38 * t);
        final margin = c.dbl('pfCoverMarginH') + 14 * t;
        final radius = c.dbl('pfCoverRadius') + 10 * t;
        return SizedBox(
          width: double.infinity,
          height: topPad + 10 + coverH,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                top: topPad + 10,
                left: margin,
                right: margin,
                height: curH,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(radius),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapUp: onCoverTapUp,
                    onLongPressStart: onCoverLongPress,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        ProfileCover(url: coverUrl),
                        if (coverBusy)
                          ColoredBox(
                            color: Colors.black.withAlpha(90),
                            child: const Center(
                              child: SizedBox(
                                width: 26,
                                height: 26,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2.5, color: Colors.white),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              if (startButtons.isNotEmpty)
                PositionedDirectional(
                  top: topPad + 20,
                  start: margin + 10,
                  child: Row(children: _spaced(startButtons)),
                ),
              if (endButtons.isNotEmpty)
                PositionedDirectional(
                  top: topPad + 20,
                  end: margin + 10,
                  child: Row(children: _spaced(endButtons)),
                ),
              Positioned(
                bottom: -overhang(c) + (coverH - curH),
                left: 0,
                right: 0,
                child: Center(
                  child: Transform.scale(
                    scale: 1 - 0.2 * t,
                    child: ProfileAvatar(
                      user: user,
                      hasStory: hasStory,
                      seen: seen,
                      radius: c.dbl('pfAvatarRadius'),
                      ring: c.dbl('pfAvatarRing'),
                      onTap: onAvatarTap,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
  }

  static List<Widget> _spaced(List<Widget> items) => [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          items[i],
        ],
      ];
}

/// الاسم + (اليوزر) + أعداد المتابَعين والمتابِعين والأصدقاء.
class ProfileIdentity extends StatelessWidget {
  const ProfileIdentity({
    super.key,
    required this.name,
    required this.handle,
    required this.following,
    required this.followers,
    required this.friends,
    this.locked = false,
  });

  final String name, handle;
  final int following, followers, friends;

  /// حساب خاص: تظهر أيقونة القفل بجوار الاسم.
  final bool locked;

  @override
  Widget build(BuildContext context) => StudioBuilder(builder: (context, c) {
        final counts = <Widget>[
          if (c.flag('pfShowFollowing')) ProfileCount(following, 'متابَعة'),
          if (c.flag('pfShowFollowers')) ProfileCount(followers, 'متابع'),
          if (c.flag('pfShowFriends')) ProfileCount(friends, 'صديق'),
        ];
        final gap = c.dbl('pfCountGap');
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      name,
                      textAlign: TextAlign.center,
                      style: context.textStyles.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w900,
                          fontSize: c.dbl('pfNameSize')),
                    ),
                  ),
                  if (locked) ...[
                    const SizedBox(width: 6),
                    AppIcon(Icons.lock_rounded, size: 18, color: context.muted),
                  ],
                ],
              ),
              const SizedBox(height: 2),
              if (kShowHandle && c.flag('pfShowHandle'))
                Text(
                  '@$handle',
                  textDirection: TextDirection.ltr,
                  style: TextStyle(color: context.muted, fontSize: 16),
                ),
              if (c.flag('pfShowCounts') && counts.isNotEmpty) ...[
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < counts.length; i++) ...[
                      if (i > 0) SizedBox(width: gap),
                      counts[i],
                    ],
                  ],
                ),
              ],
            ],
          ),
        );
      });
}
