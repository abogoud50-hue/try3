import 'package:flutter/material.dart';

import '../../app_studio.dart';
import '../theme/app_fonts.dart';

/// الشعار. كل إعداداته (الحجم، الموضع، خط الاسم وحجمه وموضعه) تأتي من
/// استوديو التخصيص ← تبويب «الشعار»، وتنطبق على كل الواجهات التي تعرضه.
class AppLogo extends StatelessWidget {
  const AppLogo({
    super.key,
    this.size = 44,
    this.showWordmark = true,
    this.light = false,
  });

  final double size;
  final bool showWordmark;

  /// نسخة فاتحة للاستخدام فوق الخلفيات الملوّنة.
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
    final brandSecondary = custom
        ? cfg.uiColor(pick('logoBgB', 'logoDarkBgB'))
        : cfg.brandSecondary(brightness);
    final letterColor = custom
        ? cfg.uiColor(pick('logoLetterColor', 'logoDarkLetterColor'))
        : Colors.white;
    final nameColor = custom
        ? cfg.uiColor(pick('logoNameColor', 'logoDarkNameColor'))
        : null;
    final subColor = custom
        ? cfg.uiColor(pick('logoSubColor', 'logoDarkSubColor'))
        : null;
    final sz = size * cfg.dbl('logoScale');
    final nameScale = cfg.dbl('logoNameScale');
    final nameFont = cfg.str('logoNameFont');

    final name = cfg.appName.trim();
    final letter = name.isEmpty ? '' : String.fromCharCode(name.runes.first);
    final mark = Transform.translate(
      offset: Offset(cfg.dbl('logoDx'), cfg.dbl('logoDy')),
      child: Container(
        width: sz,
        height: sz,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(sz * 0.32),
          gradient: light
              ? null
              : LinearGradient(
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                  colors: [brandPrimary, brandSecondary],
                ),
          color: light ? Colors.white : nameColor,
          boxShadow: [
            BoxShadow(
              color: brandPrimary.withAlpha(light ? 60 : 90),
              blurRadius: sz * 0.4,
              offset: Offset(0, sz * 0.12),
            ),
          ],
        ),
        child: Text(
          letter,
          style: TextStyle(
            fontSize: sz * 0.66,
            fontWeight: FontWeight.w900,
            height: 1,
            color: light ? brandPrimary : letterColor,
          ),
        ),
      ),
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
                    color: light ? Colors.white : null,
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
