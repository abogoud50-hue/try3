import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemNavigator;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_studio.dart';
import 'core/router/app_router.dart';
import 'core/services/live_notifications.dart';
import 'core/services/owner_service.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_controller.dart';
import 'core/widgets/app_logo.dart';
import 'core/widgets/motion.dart';

class SocialApp extends ConsumerWidget {
  const SocialApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    if (kIsWeb) {
      // على الويب: زر الرجوع يغلق النافذة/الشاشة العليا خطوة واحدة
      // بدل التنقل في سجل المتصفح.
      WidgetsBinding.instance.addPostFrameCallback(
          (_) => SystemNavigator.selectSingleEntryHistory());
    }

    return ValueListenableBuilder<ThemeMode>(
      valueListenable: ThemeController.mode,
      builder: (context, themeMode, _) => ValueListenableBuilder<AppCfg>(
      valueListenable: AppStudio.config,
      builder: (context, cfg, _) => MaterialApp.router(
        title: cfg.appName,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: themeMode,
        themeAnimationDuration: Duration.zero,
        // العربية + اتجاه RTL تلقائياً
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        scaffoldMessengerKey: rootMessengerKey,
        builder: (context, child) {
          AppLogos.precache(context);
          return ThemeReveal(
                child: OwnerAlerts(
                    child: LiveNotifications(
                        child: child ?? const SizedBox.shrink())));
        },
        routerConfig: router,
      ),
      ),
    );
  }
}
