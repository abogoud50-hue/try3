import 'loading_badge.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app_studio.dart';
import '../../data/models/app_user.dart';
import '../theme/app_colors.dart';
import 'open_profile.dart';

const _femaleNames = {
  'ريم', 'مريم', 'نور', 'هند', 'لينا', 'سلمى', 'رغد', 'جود', 'لمى', 'دانة',
  'ليلى', 'منى', 'هيا', 'وعد', 'شهد', 'أمل', 'لجين', 'غادة', 'ديما', 'رزان',
};

bool _isFemale(AppUser u) =>
    u.firstName.endsWith('ة') || _femaleNames.contains(u.firstName);

class UserAvatar extends StatelessWidget {
  const UserAvatar({
    super.key,
    required this.user,
    this.radius = 22,
    this.openProfile = false,
  });

  final AppUser user;
  final double radius;

  /// عند true: الضغط على الصورة يفتح ملف صاحبها.
  final bool openProfile;

  @override
  Widget build(BuildContext context) {
    final avatar = _avatar(context);
    if (!openProfile) return avatar;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => openUserProfile(context, user),
      child: avatar,
    );
  }

  Widget _avatar(BuildContext context) {
    final url = user.avatarUrl;
    if (url == null || url.isEmpty) return _generated();
    final size = radius * 2;
    return SizedBox(
      width: size,
      height: size,
      child: ClipOval(
        child: Image(image: CachedNetworkImageProvider(url),
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _generated(),
          loadingBuilder: (_, child, progress) =>
              progress == null
                  ? child
                  : Stack(
                      fit: StackFit.expand,
                      alignment: Alignment.center,
                      children: [
                        ColoredBox(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withAlpha(20)),
                        Center(
                            child: LoadingBadge(
                                size: (size * 0.6).clamp(14.0, 36.0))),
                      ],
                    ),
        ),
      ),
    );
  }

  Widget _generated() => ValueListenableBuilder<AppCfg>(
        valueListenable: AppStudio.config,
        builder: (context, cfg, _) => cfg.flag('avatarDefaultImage')
            ? _defaultImage()
            : cfg.flag('avatarFigure')
                ? _figure(cfg)
                : _initial(),
      );

  /// الصورة الافتراضية الموحّدة. إن تعذّر تحميلها نرجع للحرف الأول.
  Widget _defaultImage() {
    final size = radius * 2;
    return SizedBox(
      width: size,
      height: size,
      child: ClipOval(
        child: Image.asset(
          'assets/images/default_avatar.jpg',
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _initial(),
        ),
      ),
    );
  }

  Widget _figure(AppCfg cfg) {
    final female = _isFemale(user);
    return SizedBox(
      width: radius * 2,
      height: radius * 2,
      child: ClipOval(
        child: CustomPaint(
          painter: _FigurePainter(
            female: female,
            bg: cfg.uiColor(female ? 'avatarFemaleBg' : 'avatarMaleBg'),
            skin: cfg.uiColor('avatarSkin'),
            hair: cfg.uiColor(female ? 'avatarFemaleHair' : 'avatarMaleHair'),
            cloth: Color(user.colorValue),
          ),
        ),
      ),
    );
  }

  Widget _initial() {
    final base = Color(user.colorValue);
    return Container(
      width: radius * 2,
      height: radius * 2,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [base, Color.lerp(base, Colors.black, 0.25)!],
        ),
      ),
      child: Text(
        user.initial,
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w800,
          fontSize: radius * 0.9,
          height: 1,
        ),
      ),
    );
  }
}

class _FigurePainter extends CustomPainter {
  _FigurePainter({
    required this.female,
    required this.bg,
    required this.skin,
    required this.hair,
    required this.cloth,
  });

  final bool female;
  final Color bg, skin, hair, cloth;

  @override
  void paint(Canvas c, Size s) {
    final w = s.width;
    final rect = Offset.zero & s;
    c.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [bg, Color.lerp(bg, Colors.black, 0.25)!],
        ).createShader(rect),
    );

    final cx = w / 2, cy = w * 0.40, r = w * 0.2;
    final hairPaint = Paint()..color = hair;
    final skinPaint = Paint()..color = skin;

    if (female) {
      c.drawRRect(
        RRect.fromLTRBR(cx - r * 1.3, cy - r * 1.25, cx + r * 1.3,
            cy + r * 2.3, Radius.circular(r * 1.3)),
        hairPaint,
      );
    }
    // الرقبة ثم الجسم
    c.drawRRect(
      RRect.fromLTRBR(cx - r * 0.35, cy + r * 0.6, cx + r * 0.35, w * 0.74,
          Radius.circular(r * 0.2)),
      skinPaint,
    );
    c.drawOval(
      Rect.fromCenter(
          center: Offset(cx, w * 1.0), width: w * 0.92, height: w * 0.72),
      Paint()..color = cloth,
    );
    // الرأس
    c.drawCircle(Offset(cx, cy), r, skinPaint);
    // الشعر الأمامي
    c.save();
    c.clipRect(Rect.fromLTRB(0, 0, w, cy - r * (female ? 0.05 : 0.25)));
    c.drawCircle(Offset(cx, cy), r * 1.12, hairPaint);
    c.restore();
    if (female) {
      for (final dir in [-1.0, 1.0]) {
        final x = cx + dir * r * 0.98;
        c.drawRRect(
          RRect.fromLTRBR(x - r * 0.15, cy - r * 0.4, x + r * 0.15,
              cy + r * 1.1, Radius.circular(r * 0.15)),
          hairPaint,
        );
      }
    }
    // الملامح
    final eye = Paint()..color = const Color(0xFF2B2B2B);
    for (final dir in [-1.0, 1.0]) {
      c.drawCircle(Offset(cx + dir * r * 0.38, cy + r * 0.08), r * 0.09, eye);
    }
    c.drawArc(
      Rect.fromCenter(
          center: Offset(cx, cy + r * 0.38), width: r * 0.6, height: r * 0.4),
      0.2,
      math.pi - 0.4,
      false,
      Paint()
        ..color = const Color(0xFF7A3E2B)
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.07
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_FigurePainter o) =>
      o.female != female ||
      o.bg != bg ||
      o.skin != skin ||
      o.hair != hair ||
      o.cloth != cloth;
}
