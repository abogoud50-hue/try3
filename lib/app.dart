import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_studio.dart';
import 'core/router/app_router.dart';
import 'core/services/live_notifications.dart';
import 'core/theme/app_theme.dart';

class MaramApp extends ConsumerWidget {
  const MaramApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);

    return ValueListenableBuilder<AppCfg>(
      valueListenable: AppStudio.config,
      builder: (context, cfg, _) => MaterialApp.router(
        title: cfg.appName,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: ThemeMode.system,
        // العربية + اتجاه RTL تلقائياً
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        scaffoldMessengerKey: rootMessengerKey,
        builder: (context, child) =>
            LiveNotifications(child: child ?? const SizedBox.shrink()),
        routerConfig: router,
      ),
    );
  }
}
