import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app_studio.dart';
import '../../../core/config/supabase_config.dart';
import '../../../core/router/app_router.dart';
import '../../../core/widgets/maram_logo.dart';
import '../../auth/presentation/legal_dialogs.dart';

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  bool _terms = false;
  bool _ageOk = false;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<AppCfg>(
        valueListenable: AppStudio.config,
        builder: (context, cfg, _) => _body(context, cfg),
      );

  Widget _check({
    required AppCfg cfg,
    required bool value,
    required ValueChanged<bool> onChanged,
    required String text,
    Widget? links,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 28,
          height: 28,
          child: Checkbox(
            value: value,
            onChanged: (v) => onChanged(v ?? false),
            activeColor: Colors.white,
            checkColor: cfg.primary,
            side: BorderSide(color: Colors.white.withAlpha(220), width: 1.6),
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onChanged(!value),
                  child: Text(
                    text,
                    style: TextStyle(
                      color: Colors.white.withAlpha(235),
                      fontSize: 13.5,
                      height: 1.4,
                    ),
                  ),
                ),
                if (links != null) links,
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _link(String label, VoidCallback onTap) => GestureDetector(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.only(top: 4, left: 14),
          child: Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 13,
              fontWeight: FontWeight.w700,
              decoration: TextDecoration.underline,
              decorationColor: Colors.white,
            ),
          ),
        ),
      );

  Widget _body(BuildContext context, AppCfg cfg) {
    final configured = SupabaseConfig.isConfigured;
    final accepted = _terms && _ageOk;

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
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: MediaQuery.of(context).size.height -
                        MediaQuery.of(context).padding.vertical,
                  ),
                  child: IntrinsicHeight(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Spacer(flex: 1),
                        const MaramLogo(size: 72, light: true),
                        const SizedBox(height: 28),
                        Text(
                          cfg.welcomeTitle,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 36,
                            fontWeight: FontWeight.w900,
                            height: 1.25,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          cfg.welcomeSubtitle,
                          style: TextStyle(
                            color: Colors.white.withAlpha(225),
                            fontSize: 16,
                            height: 1.7,
                          ),
                        ),
                        const Spacer(flex: 2),
                        // تسجيل الدخول (الأعلى)
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: cfg.primary,
                            ),
                            onPressed: () => context.go(
                              configured
                                  ? '${AppRoutes.auth}?login=1'
                                  : AppRoutes.home,
                            ),
                            child: const Text('تسجيل الدخول'),
                          ),
                        ),
                        const SizedBox(height: 10),
                        // إنشاء حساب (يتفعّل بعد الموافقتين)
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: Colors.white.withAlpha(46),
                              foregroundColor: Colors.white,
                              disabledBackgroundColor: Colors.white.withAlpha(22),
                              disabledForegroundColor: Colors.white.withAlpha(120),
                              side: BorderSide(
                                color: Colors.white.withAlpha(accepted ? 200 : 70),
                                width: 1.5,
                              ),
                            ),
                            onPressed: (!configured || accepted)
                                ? () => context.go(
                                      configured
                                          ? '${AppRoutes.auth}?consent=1'
                                          : AppRoutes.home,
                                    )
                                : null,
                            child: const Text('إنشاء حساب'),
                          ),
                        ),
                        const SizedBox(height: 14),
                        // الموافقتان فوق بعضهما أسفل إنشاء الحساب
                        _check(
                          cfg: cfg,
                          value: _terms,
                          onChanged: (v) => setState(() => _terms = v),
                          text: 'أوافق على سياسة الخصوصية وشروط الاستخدام',
                          links: Wrap(
                            spacing: 12,
                            children: [
                              _link('سياسة الخصوصية',
                                  () => showPrivacyDialog(context)),
                              _link('شروط الاستخدام',
                                  () => showTermsDialog(context)),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        _check(
                          cfg: cfg,
                          value: _ageOk,
                          onChanged: (v) => setState(() => _ageOk = v),
                          text: 'أؤكد أن عمري 15 عاماً أو أكثر',
                        ),
                        const SizedBox(height: 36),
                      ],
                    ),
                  ),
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
