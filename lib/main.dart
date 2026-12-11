import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'app_studio.dart';
import 'bootstrap.dart';
import 'core/services/owner_service.dart';
import 'core/theme/theme_controller.dart';

Future<void> main() async {
  if (kIsWeb) usePathUrlStrategy(); // روابط نظيفة /p/<id> بدل #/
  await bootstrap();
  installErrorReporting();
  await AppStudio.init();
  await ThemeController.init();
  _registerFontLicense();
  // ذاكرة الصور: ٤٠٠ ميجا و٢٠٠٠ صورة (الافتراضي ١٠٠ ميجا و١٠٠٠).
  WidgetsFlutterBinding.ensureInitialized();
  PaintingBinding.instance.imageCache
    ..maximumSizeBytes = 400 << 20
    ..maximumSize = 2000;
  runApp(const ProviderScope(child: SocialApp()));
}

/// يعرض ترخيص خط IBM Plex Sans Arabic (SIL OFL 1.1) في صفحة التراخيص.
void _registerFontLicense() {
  LicenseRegistry.addLicense(() async* {
    try {
      final text = await rootBundle.loadString('assets/fonts/OFL.txt');
      yield LicenseEntryWithLineBreaks(['IBM Plex Sans Arabic'], text);
    } catch (_) {}
  });
}
