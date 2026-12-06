import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app_studio.dart';
import '../../../core/config/supabase_config.dart';
import '../../../core/router/app_router.dart';
import '../../../core/widgets/app_logo.dart';
import '../../auth/presentation/legal_dialogs.dart';
import '../../../core/icons/app_icons.dart';

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  bool _terms = false;
  bool _ageOk = false;
  bool _attempted = false; // حاول الضغط على إنشاء حساب دون الموافقتين

  late final TapGestureRecognizer _termsTap = TapGestureRecognizer()
    ..onTap = () => showTermsDialog(context);
  late final TapGestureRecognizer _privacyTap = TapGestureRecognizer()
    ..onTap = () => showPrivacyDialog(context);

  @override
  void dispose() {
    _termsTap.dispose();
    _privacyTap.dispose();
    super.dispose();
  }

  ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? _snack;

  void _warnConsent() {
    setState(() => _attempted = true);
    // إن كان التنبيه ظاهراً نتركه ثابتاً حتى يختفي، ثم يظهر من جديد عند الضغط
    if (_snack != null) return;
    final text = !_terms && !_ageOk
        ? 'يرجى الموافقة على شروط الاستخدام وسياسة الخصوصية وتأكيد العمر'
        : !_terms
            ? 'يرجى الموافقة على شروط الاستخدام وسياسة الخصوصية'
            : 'يرجى تأكيد أن عمرك 15 عاماً أو أكثر';
    final c = ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 3),
        backgroundColor: const Color(0xFFB3261E),
        content: Row(
          children: [
            const AppIcon(Icons.warning_amber_rounded, color: Colors.white),
            const SizedBox(width: 10),
            Expanded(child: Text(text)),
          ],
        ),
      ),
    );
    _snack = c;
    c.closed.then((_) => _snack = null);
  }

  /// ننتقل لشاشة أخرى دون أن يرافقنا التنبيه.
  void _go(String location) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    _snack = null;
    context.go(location);
  }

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
    InlineSpan? rich,
  }) {
    final bad = _attempted && !value;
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
            checkColor: cfg.brandPrimary(Theme.of(context).brightness),
            side: BorderSide(
              color: bad ? const Color(0xFFFFB4AB) : Colors.white.withAlpha(220),
              width: bad ? 2.4 : 1.6,
            ),
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 3),
            child: rich != null
                ? FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text.rich(rich, maxLines: 1, softWrap: false),
                  )
                : GestureDetector(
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
          ),
        ),
      ],
    );
  }

  TextSpan _linkSpan(String label, TapGestureRecognizer rec) => TextSpan(
        text: label,
        recognizer: rec,
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w800,
          decoration: TextDecoration.underline,
          decorationColor: Colors.white,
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
            colors: [
              cfg.brandPrimary(Theme.of(context).brightness),
              cfg.brandSecondary(Theme.of(context).brightness),
            ],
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
                        const AppLogo(size: 72, light: true),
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
                              foregroundColor: cfg.brandPrimary(Theme.of(context).brightness),
                            ),
                            onPressed: () => _go(
                              configured
                                  ? '${AppRoutes.auth}?login=1'
                                  : AppRoutes.home,
                            ),
                            child: const Text('تسجيل الدخول'),
                          ),
                        ),
                        const SizedBox(height: 10),
                        // إنشاء حساب: يمنع المتابعة دون الموافقتين مع تنبيه
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor:
                                  Colors.white.withAlpha(accepted ? 46 : 22),
                              foregroundColor:
                                  Colors.white.withAlpha(accepted ? 255 : 150),
                              side: BorderSide(
                                color: Colors.white.withAlpha(accepted ? 200 : 70),
                                width: 1.5,
                              ),
                            ),
                            onPressed: () {
                              if (configured && !accepted) {
                                _warnConsent();
                                return;
                              }
                              _go(
                                configured
                                    ? '${AppRoutes.auth}?consent=1'
                                    : AppRoutes.home,
                              );
                            },
                            child: const Text('إنشاء حساب'),
                          ),
                        ),
                        const SizedBox(height: 14),
                        // الموافقتان فوق بعضهما أسفل إنشاء الحساب
                        _check(
                          cfg: cfg,
                          value: _terms,
                          onChanged: (v) => setState(() => _terms = v),
                          text: '',
                          rich: TextSpan(
                            style: TextStyle(
                              color: Colors.white.withAlpha(235),
                              fontSize: 13.5,
                              height: 1.4,
                            ),
                            children: [
                              const TextSpan(text: 'أوافق على '),
                              _linkSpan('شروط الاستخدام', _termsTap),
                              const TextSpan(text: ' و'),
                              _linkSpan('سياسة الخصوصية', _privacyTap),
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
                        const SizedBox(height: 84),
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
