import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app_studio.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/config/supabase_config.dart';
import '../../../core/widgets/maram_logo.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<AppCfg>(
        valueListenable: AppStudio.config,
        builder: (context, cfg, _) => _body(context, cfg),
      );

  Widget _body(BuildContext context, AppCfg cfg) {
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [cfg.primary, cfg.secondary],
          ),
        ),
        child: Stack(
          children: [
            const Positioned(top: -90, left: -70, child: _Orb(size: 280, alpha: 30)),
            const Positioned(bottom: 150, right: -100, child: _Orb(size: 320, alpha: 20)),
            const Positioned(top: 210, right: 40, child: _Orb(size: 70, alpha: 40)),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Spacer(flex: 2),
                    const MaramLogo(size: 72, light: true),
                    const SizedBox(height: 36),
                    Text(
                      cfg.welcomeTitle,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 36,
                        fontWeight: FontWeight.w900,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      cfg.welcomeSubtitle,
                      style: TextStyle(
                        color: Colors.white.withAlpha(225),
                        fontSize: 16,
                        height: 1.7,
                      ),
                    ),
                    const Spacer(flex: 3),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: cfg.primary,
                        ),
                        onPressed: () => context.go(
                          SupabaseConfig.isConfigured
                              ? AppRoutes.auth
                              : AppRoutes.home,
                        ),
                        child: Text(cfg.startText),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: TextButton(
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.white,
                          minimumSize: const Size(0, 48),
                        ),
                        onPressed: () => context.go(
                          SupabaseConfig.isConfigured
                              ? '${AppRoutes.auth}?login=1'
                              : AppRoutes.home,
                        ),
                        child: const Text('لدي حساب بالفعل'),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Center(
                      child: Text(
                        'بمتابعتك فأنت توافق على الشروط وسياسة الخصوصية',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white.withAlpha(170),
                          fontSize: 12,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Orb extends StatelessWidget {
  const _Orb({required this.size, required this.alpha});

  final double size;
  final int alpha;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white.withAlpha(alpha),
      ),
    );
  }
}
