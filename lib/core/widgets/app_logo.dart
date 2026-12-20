import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../app_studio.dart';
import '../theme/app_fonts.dart';
import 'logo_data.dart';

/// الشعارات مفكوكة الترميز مرة واحدة ومحفوظة في الذاكرة: لا شبكة ولا أصول.
class AppLogos {
  AppLogos._();

  static final MemoryImage nadim = MemoryImage(base64Decode(kNadimLogoB64));
  static final MemoryImage bawh = MemoryImage(base64Decode(kBawhLogoB64));

  /// الشكل وحده بلا خلفية (يُلوَّن وقت العرض).
  static final MemoryImage nadimGlyph =
      MemoryImage(base64Decode(kNadimGlyphB64));
  static final MemoryImage bawhGlyph =
      MemoryImage(base64Decode(kBawhGlyphB64));

  static bool _done = false;

  /// يفك ترميز الشعارات مسبقاً عند الإقلاع ليظهر كل شيء في أول إطار.
  static void precache(BuildContext context) {
    if (_done) return;
    _done = true;
    for (final i in [nadim, bawh, nadimGlyph, bawhGlyph]) {
      precacheImage(i, context);
    }
  }
}

/// شعار نديم. الحجم والموضع (logoScale / logoDx / logoDy) وخط الاسم تأتي من
/// استوديو التخصيص ← تبويب «الشعار».
class AppLogo extends StatelessWidget {
  const AppLogo({
    super.key,
    this.size = 44,
    this.showWordmark = true,
    this.light = false,
    this.studio = true,
    this.useDx = true,
  });

  /// حجم الشعار الموحّد في الشريط العلوي (الرئيسية والاستكشاف والرسائل وبوح).
  static const double barSize = 38;

  /// المسافة الثابتة بين الشعار والاسم (لا تتأثر بإزاحات الاستوديو).
  static const double wordmarkGap = 8;

  /// ارتفاع الشريط العلوي: يكبر مع تكبير الشعار من الاستوديو، ومشترك بين
  /// الصفحات لتبقى أيقونة نديم بنفس الحجم والارتفاع عند التنقل.
  static double barHeight(AppCfg cfg) {
    final h = barSize * cfg.dbl('logoScale') + 26;
    return h > 64 ? h : 64;
  }

  final double size;
  final bool showWordmark;

  /// نسخة للاستخدام فوق الخلفيات الملوّنة (يصير نص الاسم أبيض).
  final bool light;

  /// يطبّق حجم/موضع الشعار من الاستوديو.
  final bool studio;

  /// يطبّق الإزاحة الأفقية من الاستوديو (تُعطَّل حيث الشعار في الزاوية).
  final bool useDx;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<AppCfg>(
        valueListenable: AppStudio.config,
        builder: (context, cfg, _) => LogoLockup(
          cfg: cfg,
          image: AppLogos.nadim,
          title: cfg.appName,
          subtitle: cfg.appNameEn,
          size: size,
          showWordmark: showWordmark,
          light: light,
          studio: studio,
          useDx: useDx,
        ),
      );
}

/// شعار منصة بوح (القلب وصدى الصوت). مع الاسم يظهر بنفس تنسيق شعار نديم:
/// «بوح» وتحته «NADIM».
class BawhLogo extends StatelessWidget {
  const BawhLogo({
    super.key,
    this.size = 32,
    this.showWordmark = false,
    this.studio = false,
    this.useDx = true,
  });

  final double size;
  final bool showWordmark;
  final bool studio;
  final bool useDx;

  @override
  Widget build(BuildContext context) {
    if (!showWordmark) return LogoMark(image: AppLogos.bawh, size: size);
    return ValueListenableBuilder<AppCfg>(
      valueListenable: AppStudio.config,
      builder: (context, cfg, _) => LogoLockup(
        cfg: cfg,
        image: AppLogos.bawh,
        title: 'بوح',
        subtitle: cfg.appNameEn,
        size: size,
        showWordmark: true,
        studio: studio,
        useDx: useDx,
      ),
    );
  }
}

/// الشعار + الاسم (عربي كبير وتحته الاسم اللاتيني) بمسافة ثابتة بينهما.
class LogoLockup extends StatelessWidget {
  const LogoLockup({
    super.key,
    required this.cfg,
    required this.image,
    required this.title,
    required this.subtitle,
    required this.size,
    this.showWordmark = true,
    this.light = false,
    this.studio = true,
    this.useDx = true,
  });

  final AppCfg cfg;
  final MemoryImage image;
  final String title;
  final String subtitle;
  final double size;
  final bool showWordmark;
  final bool light;
  final bool studio;
  final bool useDx;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final isDark = brightness == Brightness.dark;
    final custom = cfg.flag('logoCustomColors') && !light;
    String pick(String l, String d) => isDark ? d : l;
    final brandPrimary = custom
        ? cfg.uiColor(pick('logoBgA', 'logoDarkBgA'))
        : cfg.brandPrimary(brightness);
    final nameColor = custom
        ? cfg.uiColor(pick('logoNameColor', 'logoDarkNameColor'))
        : null;
    final subColor = custom
        ? cfg.uiColor(pick('logoSubColor', 'logoDarkSubColor'))
        : null;
    final sz = studio ? size * cfg.dbl('logoScale') : size;
    final nameScale = cfg.dbl('logoNameScale');
    final nameFont = cfg.str('logoNameFont');

    final mark = LogoMark(image: image, size: sz);
    final offset = studio
        ? Offset(useDx ? cfg.dbl('logoDx') : 0, cfg.dbl('logoDy'))
        : Offset.zero;

    if (!showWordmark) return Transform.translate(offset: offset, child: mark);

    return Transform.translate(
      offset: offset,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          mark,
          const SizedBox(width: AppLogo.wordmarkGap),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: AppFonts.style(
                  nameFont,
                  TextStyle(
                    fontSize: sz * 0.5 * nameScale,
                    fontWeight: FontWeight.w900,
                    height: 1.1,
                    color: light ? Colors.white : nameColor,
                  ),
                ),
              ),
              Text(
                subtitle,
                style: AppFonts.style(
                  nameFont,
                  TextStyle(
                    fontSize: sz * 0.2 * nameScale,
                    letterSpacing: sz * 0.07,
                    fontWeight: FontWeight.w700,
                    height: 1.1,
                    color: light ? Colors.white70 : (subColor ?? brandPrimary),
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

/// صورة الشعار من الذاكرة: بلا انتظار، وتُفكّ بدقة الشاشة فقط.
class LogoMark extends StatelessWidget {
  const LogoMark({super.key, required this.image, required this.size});

  final MemoryImage image;
  final double size;

  @override
  Widget build(BuildContext context) {
    final px = (size * MediaQuery.devicePixelRatioOf(context)).round();
    return Image(
      image: ResizeImage(image, width: px > 256 ? 256 : px),
      width: size,
      height: size,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.high,
      gaplessPlayback: true,
      isAntiAlias: true,
    );
  }
}

/// شكل الشعار بلا خلفية: أسود في الوضع الفاتح وأبيض في الداكن.
class LogoGlyph extends StatelessWidget {
  const LogoGlyph({super.key, required this.image, required this.size});

  final MemoryImage image;
  final double size;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final px = (size * MediaQuery.devicePixelRatioOf(context)).round();
    return Image(
      image: ResizeImage(image, width: px > 160 ? 160 : px),
      width: size,
      height: size,
      fit: BoxFit.contain,
      color: dark ? Colors.white : Colors.black,
      colorBlendMode: BlendMode.srcIn,
      filterQuality: FilterQuality.high,
      gaplessPlayback: true,
      isAntiAlias: true,
    );
  }
}
