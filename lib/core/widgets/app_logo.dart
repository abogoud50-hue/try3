import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../app_studio.dart';
import '../theme/app_fonts.dart';
import 'logo_data.dart';

/// الشعاران مفكوكا الترميز مرة واحدة ومحفوظان في الذاكرة: لا شبكة ولا أصول.
class AppLogos {
  AppLogos._();

  static final Uint8List nadimBytes = base64Decode(kNadimLogoB64);
  static final Uint8List bawhBytes = base64Decode(kBawhLogoB64);

  static final MemoryImage nadim = MemoryImage(nadimBytes);
  static final MemoryImage bawh = MemoryImage(bawhBytes);

  static bool _done = false;

  /// يفك ترميز الشعارين مسبقاً عند الإقلاع ليظهرا في أول إطار.
  static void precache(BuildContext context) {
    if (_done) return;
    _done = true;
    precacheImage(nadim, context);
    precacheImage(bawh, context);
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
  });

  final double size;
  final bool showWordmark;

  /// نسخة للاستخدام فوق الخلفيات الملوّنة (يصير نص الاسم أبيض).
  final bool light;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<AppCfg>(
        valueListenable: AppStudio.config,
        builder: (context, cfg, _) => _build(context, cfg),
      );

  Widget _build(BuildContext context, AppCfg cfg) {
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
    final sz = size * cfg.dbl('logoScale');
    final nameScale = cfg.dbl('logoNameScale');
    final nameFont = cfg.str('logoNameFont');

    final mark = Transform.translate(
      offset: Offset(cfg.dbl('logoDx'), cfg.dbl('logoDy')),
      child: LogoMark(image: AppLogos.nadim, size: sz),
    );

    if (!showWordmark) return mark;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        mark,
        SizedBox(width: sz * 0.28),
        Transform.translate(
          offset: Offset(cfg.dbl('logoNameDx'), cfg.dbl('logoNameDy')),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                cfg.appName,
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
                cfg.appNameEn,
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
        ),
      ],
    );
  }
}

/// شعار منصة بوح (القلب وصدى الصوت).
class BawhLogo extends StatelessWidget {
  const BawhLogo({super.key, this.size = 32});

  final double size;

  @override
  Widget build(BuildContext context) =>
      LogoMark(image: AppLogos.bawh, size: size);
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
