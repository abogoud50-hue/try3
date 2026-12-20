import 'dart:async';

import 'package:flutter/material.dart';
import '../../../data/supabase/account_store.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/router/app_router.dart';
import '../../../core/config/features.dart';
import '../../../core/utils/arabic_numbers.dart';
import '../../../core/utils/name_rules.dart';
import '../../../core/widgets/app_logo.dart';
import '../../../data/providers.dart';
import 'legal_dialogs.dart';
import '../../../core/icons/app_icons.dart';

const _months = [
  'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
  'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر',
];

final _emailRe = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]{2,}$');

const _minAge = 15;
const _loginError = 'البريد الإلكتروني أو كلمة المرور غير صحيحة';
final _handleRe = RegExp(r'^[A-Za-z0-9]{3,20}$');

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({
    super.key,
    this.startInLogin = false,
    this.preAccepted = false,
    this.bawh = false,
  });

  final bool startInLogin;

  /// وافق المستخدم على الشروط وأكّد عمره في صفحة البداية.
  final bool preAccepted;

  /// قادم من رابط بوح: يُسجَّل الحساب كزائر مؤقت.
  final bool bawh;

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  late bool _login = widget.startInLogin;
  int _step = 0;

  final _first = TextEditingController();
  final _second = TextEditingController();
  final _third = TextEditingController();
  final _handle = TextEditingController();
  final _email = TextEditingController();
  final _ident = TextEditingController();
  final _pass = TextEditingController();

  int? _year;
  int? _month;
  int? _day;
  String? _gender; // إجباري: male | female

  final _code = TextEditingController();

  late bool _terms = widget.preAccepted;
  late bool _ageOk = widget.preAccepted;

  bool _verify = false;
  String _verifyEmail = '';
  int _cooldown = 0;
  Timer? _timer;

  bool _busy = false;
  String? _msg;
  bool _msgIsError = true;

  // استعادة كلمة المرور: 0 لا شيء، 1 إدخال البريد، 2 إدخال الرمز، 3 كلمة مرور جديدة
  int _forgot = 0;
  String _forgotEmail = '';
  final _newPass = TextEditingController();
  final _newPass2 = TextEditingController();

  // أنواع الخطوات: 0 الاسم، 1 الميلاد والجنس، 2 اليوزر (مخفي مؤقتاً)، 3 البريد
  static const _kinds = kShowHandle ? [0, 1, 2, 3] : [0, 1, 3];
  static const _stepTitles = {
    0: 'ما اسمك؟',
    1: 'تاريخ ميلادك',
    2: 'اختر اسم المستخدم',
    3: 'اربط حسابك بالبريد الإلكتروني',
  };
  static const _identLabel =
      kShowHandle ? 'البريد الإلكتروني أو اسم المستخدم' : 'البريد الإلكتروني';

  @override
  void dispose() {
    _timer?.cancel();
    for (final c in [
      _first, _second, _third, _handle, _email, _ident, _pass, _code,
      _newPass, _newPass2,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _startCooldown([int seconds = 60]) {
    _timer?.cancel();
    setState(() => _cooldown = seconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_cooldown <= 1) {
        t.cancel();
        setState(() => _cooldown = 0);
      } else {
        setState(() => _cooldown--);
      }
    });
  }

  static int _ageOf(int y, int m, int d) {
    final now = DateTime.now();
    var age = now.year - y;
    if (now.month < m || (now.month == m && now.day < d)) age--;
    return age;
  }

  void _err(String m) => setState(() {
        _msg = m;
        _msgIsError = true;
      });

  void _info(String m) => setState(() {
        _msg = m;
        _msgIsError = false;
      });

  String get _fullName => [_first.text, _second.text, _third.text]
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .join(' ');

  // ───────────── التنقل بين خطوات إنشاء الحساب ─────────────
  Future<void> _next() async {
    setState(() => _msg = null);
    switch (_kinds[_step]) {
      case 0:
        final nameErr = validateFullName(_fullName);
        if (nameErr != null) return _err(nameErr);
        setState(() => _step = _step + 1);
      case 1:
        final y = _year, m = _month, d = _day;
        if (y == null || m == null || d == null) {
          return _err('اختر السنة والشهر واليوم');
        }
        if (_ageOf(y, m, d) < _minAge) {
          return _err('لا يمكن التسجيل لمن عمره أقل من $_minAge سنة');
        }
        if (_gender == null) return _err('اختر الجنس');
        setState(() => _step = _step + 1);
      case 2:
        final h = _handle.text.trim();
        if (!_handleRe.hasMatch(h)) {
          return _err('اسم المستخدم: حروف إنجليزية وأرقام فقط (من 3 إلى 20)');
        }
        setState(() => _busy = true);
        try {
          final ok = await Supabase.instance.client
              .rpc('handle_available', params: {'h': h});
          if (ok != true) {
            _err('اسم المستخدم مستخدم، اختر غيره');
          } else if (mounted) {
            setState(() => _step = _step + 1);
          }
        } catch (_) {
          _err('تعذّر التحقق، حاول مرة أخرى');
        } finally {
          if (mounted) setState(() => _busy = false);
        }
      case 3:
        await _signUp();
    }
  }

  Future<void> _signUp() async {
    final email = _email.text.trim();
    final pass = _pass.text;

    final nameErr = validateFullName(_fullName);
    if (nameErr != null) return _err(nameErr);
    final y = _year, m = _month, d = _day;
    if (y == null || m == null || d == null || _ageOf(y, m, d) < _minAge) {
      return _err('لا يمكن التسجيل لمن عمره أقل من $_minAge سنة');
    }
    if (_gender == null) return _err('اختر الجنس');
    if (!_emailRe.hasMatch(email)) {
      return _err('أدخل بريداً إلكترونياً صحيحاً');
    }
    if (pass.length < 6) return _err('كلمة المرور 6 أحرف على الأقل');
    if (!_terms || !_ageOk) {
      return _err('يجب الموافقة على الشروط وتأكيد العمر لإنشاء الحساب');
    }

    final mm = m.toString().padLeft(2, '0');
    final dd = d.toString().padLeft(2, '0');
    setState(() {
      _busy = true;
      _msg = null;
    });
    final sb = Supabase.instance.client;
    try {
      final res = await sb.auth.signUp(
        email: email,
        password: pass,
        data: {
          'name': _fullName,
          if (kShowHandle) 'handle': _handle.text.trim().toLowerCase(),
          'gender': _gender,
          'birth_date': '$y-$mm-$dd',
          'terms_accepted': true,
          'age_confirmed': true,
          if (widget.bawh) 'bawh': 'true',
        },
      );

      // البريد مسجّل ومفعّل مسبقاً: Supabase يعيد مستخدماً بلا هويات
      if (res.user?.identities?.isEmpty ?? false) {
        return _err('هذا البريد مسجّل مسبقاً، سجّل الدخول');
      }

      // إن رجعت جلسة فمعناه أن التحقق بالبريد غير مفعّل في الخادم
      if (res.session != null) {
        await sb.auth.signOut();
        return _err('التحقق بالبريد غير مفعّل حالياً، حاول لاحقاً');
      }

      if (!mounted) return;
      setState(() {
        _verify = true;
        _verifyEmail = email;
        _code.clear();
        _msg = null;
      });
      _startCooldown();
    } on AuthException catch (e) {
      _err(_signUpMessage(e));
    } catch (_) {
      _err('حدث خطأ، حاول مرة أخرى');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ───────────── التحقق من رمز البريد ─────────────
  Future<void> _verifyCode() async {
    final code = _code.text.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      return _err('أدخل الرمز المكوّن من 6 أرقام');
    }
    setState(() {
      _busy = true;
      _msg = null;
    });
    try {
      final res = await Supabase.instance.client.auth.verifyOTP(
        type: OtpType.signup,
        email: _verifyEmail,
        token: code,
      );
      if (res.session == null) {
        _err('الرمز غير صحيح أو منتهي الصلاحية');
        return;
      }
      ref.invalidate(currentUserProvider);
      if (mounted) context.go(PendingLink.take() ?? AppRoutes.home);
    } on AuthException {
      _err('الرمز غير صحيح أو منتهي الصلاحية');
    } catch (_) {
      _err('حدث خطأ، حاول مرة أخرى');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resend() async {
    setState(() {
      _busy = true;
      _msg = null;
    });
    try {
      await Supabase.instance.client.auth
          .resend(type: OtpType.signup, email: _verifyEmail);
      if (!mounted) return;
      _info('تم إرسال رمز جديد إلى بريدك');
      _startCooldown();
    } on AuthException catch (e) {
      _err(e.message.toLowerCase().contains('rate')
          ? 'انتظر قليلاً ثم أعد المحاولة'
          : 'تعذّر إرسال الرمز، حاول لاحقاً');
    } catch (_) {
      _err('حدث خطأ، حاول مرة أخرى');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ───────────── استعادة كلمة المرور ─────────────
  void _openForgot() => setState(() {
        _forgot = 1;
        _msg = null;
        _pass.clear();
        _code.clear();
      });

  void _closeForgot() {
    // بعد التحقق من الرمز تكون هناك جلسة مؤقتة: ننهيها عند الرجوع
    if (_forgot == 3) Supabase.instance.client.auth.signOut();
    _closeForgotState();
  }

  void _closeForgotState() => setState(() {
        _forgot = 0;
        _msg = null;
        _code.clear();
        _newPass.clear();
        _newPass2.clear();
        _timer?.cancel();
        _cooldown = 0;
      });

  Future<void> _sendResetCode({bool resend = false}) async {
    final ident = _ident.text.trim();
    if (!resend && ident.isEmpty) {
      return _err(kShowHandle
          ? 'أدخل البريد الإلكتروني أو اسم المستخدم'
          : 'أدخل البريد الإلكتروني');
    }
    setState(() {
      _busy = true;
      _msg = null;
    });
    final sb = Supabase.instance.client;
    try {
      var email = resend ? _forgotEmail : ident;
      if (!resend && !ident.contains('@')) {
        final r = await sb.rpc('login_email_for', params: {'identifier': ident});
        if (r is! String || r.isEmpty) {
          return _err('لا يوجد حساب بهذا البريد أو اسم المستخدم');
        }
        email = r;
      } else if (!resend && !_emailRe.hasMatch(email)) {
        return _err('أدخل بريداً إلكترونياً صحيحاً');
      }
      await sb.auth.resetPasswordForEmail(email);
      if (!mounted) return;
      setState(() {
        _forgot = 2;
        _forgotEmail = email;
        _code.clear();
      });
      _info('أرسلنا رمز التحقق إلى بريدك');
      _startCooldown();
    } on AuthException catch (e) {
      final m = e.message.toLowerCase();
      _err(m.contains('rate') || m.contains('too many') || m.contains('seconds')
          ? 'انتظر قليلاً ثم أعد المحاولة'
          : 'تعذّر إرسال الرمز، حاول لاحقاً');
    } catch (_) {
      _err('حدث خطأ، حاول مرة أخرى');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verifyResetCode() async {
    final code = _code.text.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      return _err('أدخل الرمز المكوّن من 6 أرقام');
    }
    setState(() {
      _busy = true;
      _msg = null;
    });
    try {
      final res = await Supabase.instance.client.auth.verifyOTP(
        type: OtpType.recovery,
        email: _forgotEmail,
        token: code,
      );
      if (res.session == null) {
        _err('الرمز غير صحيح أو منتهي الصلاحية');
        return;
      }
      if (mounted) {
        setState(() {
          _forgot = 3;
          _msg = null;
        });
      }
    } on AuthException {
      _err('الرمز غير صحيح أو منتهي الصلاحية');
    } catch (_) {
      _err('حدث خطأ، حاول مرة أخرى');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _saveNewPassword() async {
    final p1 = _newPass.text;
    final p2 = _newPass2.text;
    if (p1.length < 6) return _err('كلمة المرور 6 أحرف على الأقل');
    if (p1 != p2) return _err('كلمتا المرور غير متطابقتين');
    setState(() {
      _busy = true;
      _msg = null;
    });
    final sb = Supabase.instance.client;
    try {
      await sb.auth.updateUser(UserAttributes(password: p1));
      // نُنهي الجلسة المؤقتة ليسجّل المستخدم دخوله بكلمة المرور الجديدة
      await sb.auth.signOut();
      ref.invalidate(currentUserProvider);
      if (!mounted) return;
      setState(() {
        _forgot = 0;
        _login = true;
        _pass.clear();
        _newPass.clear();
        _newPass2.clear();
        _code.clear();
      });
      _info('تم تغيير كلمة المرور، سجّل الدخول بها الآن');
    } on AuthException catch (e) {
      final m = e.message.toLowerCase();
      _err(m.contains('same')
          ? 'اختر كلمة مرور مختلفة عن القديمة'
          : m.contains('password')
              ? 'كلمة المرور ضعيفة، اختر كلمة أقوى'
              : 'تعذّر تغيير كلمة المرور، حاول من جديد');
    } catch (_) {
      _err('حدث خطأ، حاول مرة أخرى');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ───────────── تسجيل الدخول (إيميل أو يوزر + كلمة السر) ─────────────
  Future<void> _signIn() async {
    final ident = _ident.text.trim();
    final pass = _pass.text;
    if (ident.isEmpty || pass.isEmpty) {
      return _err(kShowHandle
          ? 'أدخل البريد أو اسم المستخدم وكلمة المرور'
          : 'أدخل البريد وكلمة المرور');
    }
    setState(() {
      _busy = true;
      _msg = null;
    });
    final sb = Supabase.instance.client;
    var email = ident;
    try {
      if (!ident.contains('@')) {
        final r = await sb.rpc('login_email_for', params: {'identifier': ident});
        if (r is! String || r.isEmpty) {
          _err(_loginError);
          return;
        }
        email = r;
      }
      await sb.auth.signInWithPassword(email: email, password: pass);
      if (await AccountStore.isDeactivated()) {
        await AccountStore.remove(sb.auth.currentUser?.id);
        await sb.auth.signOut();
        ref.invalidate(currentUserProvider);
        return _err('حسابك موقوف مؤقتاً، حاول الدخول بعد انتهاء المدة');
      }
      ref.invalidate(currentUserProvider);
      if (mounted) context.go(PendingLink.take() ?? AppRoutes.home);
    } on AuthException catch (e) {
      final m = e.message.toLowerCase();
      if (m.contains('not confirmed')) {
        await _goVerifyFromLogin(email);
      } else if (m.contains('rate limit') || m.contains('too many')) {
        _err('محاولات كثيرة، انتظر قليلاً ثم حاول مرة أخرى');
      } else {
        _err(_loginError);
      }
    } catch (_) {
      _err('حدث خطأ، حاول مرة أخرى');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// حساب لم يُفعَّل بريده: ننتقل لإدخال الرمز ونرسل رمزاً جديداً.
  Future<void> _goVerifyFromLogin(String email) async {
    var sent = false;
    try {
      await Supabase.instance.client.auth
          .resend(type: OtpType.signup, email: email);
      sent = true;
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _verify = true;
      _verifyEmail = email;
      _code.clear();
      _msg = sent
          ? 'حسابك غير مفعّل. أرسلنا رمز تحقق إلى بريدك'
          : 'حسابك غير مفعّل. اضغط إعادة إرسال الرمز';
      _msgIsError = false;
    });
    if (sent) _startCooldown();
  }

  String _signUpMessage(AuthException e) {
    final m = e.message.toLowerCase();
    if (m.contains('already')) return 'هذا البريد مسجّل مسبقاً';
    if (m.contains('database error')) {
      return 'بيانات التسجيل غير صحيحة، راجع الاسم وتاريخ الميلاد';
    }
    if (m.contains('rate limit') || m.contains('too many')) {
      return 'محاولات كثيرة، انتظر قليلاً ثم حاول مرة أخرى';
    }
    if (m.contains('password')) return 'كلمة المرور ضعيفة، اختر كلمة أقوى';
    return 'تعذّر إنشاء الحساب، حاول مرة أخرى';
  }

  // ───────────── الواجهة ─────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const AppLogo(size: 32, showWordmark: false),
            const SizedBox(width: 10),
            Text(_forgot > 0
                ? 'استعادة كلمة المرور'
                : _verify
                    ? 'تأكيد البريد'
                    : (_login ? 'تسجيل الدخول' : 'إنشاء حساب')),
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          if (_forgot > 0)
            ..._forgotFields()
          else if (_verify)
            ..._verifyFields()
          else if (_login)
            ..._loginFields()
          else
            ..._signupFields(),
          if (_msg != null) ...[
            const SizedBox(height: 14),
            _msgWidget(),
          ],
          const SizedBox(height: 20),
          _buttons(),
          if (_forgot > 0)
            TextButton(
              onPressed: _busy ? null : _closeForgot,
              child: const Text('رجوع لتسجيل الدخول'),
            )
          else if (_verify)
            TextButton(
              onPressed: _busy
                  ? null
                  : () => setState(() {
                        _verify = false;
                        _msg = null;
                        _code.clear();
                      }),
              child: const Text('رجوع'),
            )
          else
            TextButton(
              onPressed: _busy
                  ? null
                  : () => setState(() {
                        _login = !_login;
                        _step = 0;
                        _msg = null;
                      }),
              child: Text(_login ? 'ليس لدي حساب' : 'لدي حساب بالفعل'),
            ),
        ],
      ),
    );
  }

  Widget _msgWidget() {
    final cs = Theme.of(context).colorScheme;
    if (!_msgIsError) return Text(_msg!, textAlign: TextAlign.center);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppIcon(Icons.warning_amber_rounded, size: 20, color: cs.error),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            _msg!,
            textAlign: TextAlign.center,
            style: TextStyle(color: cs.error),
          ),
        ),
      ],
    );
  }

  Widget _buttons() {
    final spinner = const SizedBox(
      width: 20,
      height: 20,
      child: CircularProgressIndicator(strokeWidth: 2),
    );
    if (_forgot > 0) {
      return FilledButton(
        onPressed: _busy
            ? null
            : () {
                switch (_forgot) {
                  case 1:
                    _sendResetCode();
                  case 2:
                    _verifyResetCode();
                  default:
                    _saveNewPassword();
                }
              },
        child: _busy
            ? spinner
            : Text(switch (_forgot) {
                1 => 'إرسال رمز التحقق',
                2 => 'تحقق من الرمز',
                _ => 'حفظ كلمة المرور الجديدة',
              }),
      );
    }
    if (_verify) {
      return FilledButton(
        onPressed: _busy ? null : _verifyCode,
        child: _busy ? spinner : const Text('تحقق وفعّل الحساب'),
      );
    }
    if (_login) {
      return FilledButton(
        onPressed: _busy ? null : _signIn,
        child: _busy ? spinner : const Text('دخول'),
      );
    }
    return Row(
      children: [
        if (_step > 0) ...[
          OutlinedButton(
            onPressed:
                _busy ? null : () => setState(() {
                      _step--;
                      _msg = null;
                    }),
            child: const Text('السابق'),
          ),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: FilledButton(
            onPressed: _busy ? null : _next,
            child: _busy
                ? spinner
                : Text(_step == _kinds.length - 1 ? 'إنشاء الحساب' : 'التالي'),
          ),
        ),
      ],
    );
  }

  List<Widget> _loginFields() => [
        TextField(
          controller: _ident,
          textDirection: TextDirection.ltr,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(
            labelText: _identLabel,
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _pass,
          obscureText: true,
          textDirection: TextDirection.ltr,
          decoration: const InputDecoration(labelText: 'كلمة المرور'),
          onSubmitted: (_) => _signIn(),
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            onPressed: _busy ? null : _openForgot,
            child: const Text('نسيت كلمة المرور؟'),
          ),
        ),
      ];

  List<Widget> _signupFields() {
    return [
      LinearProgressIndicator(value: (_step + 1) / _kinds.length),
      const SizedBox(height: 8),
      Text(
        'الخطوة ${toArabicDigits(_step + 1)} من ${toArabicDigits(_kinds.length)}',
        style: Theme.of(context).textTheme.labelMedium,
      ),
      const SizedBox(height: 16),
      Text(
        _stepTitles[_kinds[_step]]!,
        style: Theme.of(context)
            .textTheme
            .titleLarge
            ?.copyWith(fontWeight: FontWeight.w900),
      ),
      const SizedBox(height: 16),
      ...switch (_kinds[_step]) {
        0 => _nameStep(),
        1 => _dateStep(),
        2 => _handleStep(),
        _ => _emailStep(),
      },
    ];
  }

  List<Widget> _nameStep() {
    final fmt = [
      FilteringTextInputFormatter.allow(RegExp(r'[\u0621-\u064AA-Za-z]')),
    ];
    Widget field(TextEditingController c, String label) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: TextField(
            controller: c,
            inputFormatters: fmt,
            maxLength: 18,
            decoration: InputDecoration(labelText: label, counterText: ''),
          ),
        );
    return [
      field(_first, 'الاسم الأول'),
      field(_second, 'الاسم الثاني (اختياري)'),
      field(_third, 'الاسم الثالث'),
    ];
  }

  List<Widget> _dateStep() {
    final now = DateTime.now();
    final maxDay = DateUtils.getDaysInMonth(_year ?? 2000, _month ?? 1);
    return [
      Row(
        children: [
          Expanded(
            child: DropdownButtonFormField<int>(
              value: _year,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'السنة'),
              items: [
                for (var y = now.year; y >= now.year - 100; y--)
                  DropdownMenuItem(value: y, child: Text('$y')),
              ],
              onChanged: (v) => setState(() {
                _year = v;
                if (_day != null &&
                    _day! > DateUtils.getDaysInMonth(v ?? 2000, _month ?? 1)) {
                  _day = null;
                }
              }),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: DropdownButtonFormField<int>(
              value: _month,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'الشهر'),
              items: [
                for (var m = 1; m <= 12; m++)
                  DropdownMenuItem(value: m, child: Text(_months[m - 1])),
              ],
              onChanged: (v) => setState(() {
                _month = v;
                if (_day != null &&
                    _day! > DateUtils.getDaysInMonth(_year ?? 2000, v ?? 1)) {
                  _day = null;
                }
              }),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: DropdownButtonFormField<int>(
              value: _day,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'اليوم'),
              items: [
                for (var d = 1; d <= maxDay; d++)
                  DropdownMenuItem(value: d, child: Text('$d')),
              ],
              onChanged: (v) => setState(() => _day = v),
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      DropdownButtonFormField<String>(
        value: _gender,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'الجنس'),
        items: const [
          DropdownMenuItem(value: 'male', child: Text('ذكر')),
          DropdownMenuItem(value: 'female', child: Text('أنثى')),
        ],
        onChanged: (v) => setState(() => _gender = v),
      ),
    ];
  }

  List<Widget> _handleStep() => [
        TextField(
          controller: _handle,
          textDirection: TextDirection.ltr,
          maxLength: 20,
          onChanged: (v) {
            final t = v.trim();
            if (t.isNotEmpty && !RegExp(r'^[A-Za-z0-9]+$').hasMatch(t)) {
              _err('اسم المستخدم: حروف إنجليزية وأرقام فقط (من 3 إلى 20)');
            } else if (_msg != null && _msgIsError) {
              setState(() => _msg = null);
            }
          },
          decoration: const InputDecoration(
            labelText: 'اسم المستخدم',
            counterText: '',
          ),
        ),
      ];

  List<Widget> _emailStep() => [
        TextField(
          controller: _email,
          textDirection: TextDirection.ltr,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(labelText: 'البريد الإلكتروني'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _pass,
          obscureText: true,
          textDirection: TextDirection.ltr,
          decoration: const InputDecoration(labelText: 'كلمة المرور'),
        ),
        if (!widget.preAccepted) ...[
        const SizedBox(height: 12),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: _terms,
          onChanged: (v) => setState(() => _terms = v ?? false),
          title: const Text('أوافق على سياسة الخصوصية وشروط الاستخدام'),
          subtitle: Wrap(
            children: [
              TextButton(
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: () => showPrivacyDialog(context),
                child: const Text('سياسة الخصوصية'),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: () => showTermsDialog(context),
                child: const Text('شروط الاستخدام'),
              ),
            ],
          ),
        ),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: _ageOk,
          onChanged: (v) => setState(() => _ageOk = v ?? false),
          title: Text('أؤكد أن عمري $_minAge عاماً أو أكثر'),
        ),
        ],
      ];

  List<Widget> _forgotFields() => switch (_forgot) {
        1 => [
            Text(
              kShowHandle
                  ? 'أدخل بريدك الإلكتروني أو اسم المستخدم وسنرسل إليك رمز تحقق'
                  : 'أدخل بريدك الإلكتروني وسنرسل إليك رمز تحقق',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _ident,
              autofocus: true,
              textDirection: TextDirection.ltr,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                labelText: _identLabel,
              ),
              onSubmitted: (_) => _sendResetCode(),
            ),
          ],
        2 => [
            const Text(
              'أرسلنا رمز تحقق من 6 أرقام إلى بريدك',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              _forgotEmail,
              textAlign: TextAlign.center,
              textDirection: TextDirection.ltr,
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _code,
              autofocus: true,
              textAlign: TextAlign.center,
              textDirection: TextDirection.ltr,
              keyboardType: TextInputType.number,
              maxLength: 6,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              style: const TextStyle(
                fontSize: 28,
                letterSpacing: 8,
                fontWeight: FontWeight.w800,
              ),
              decoration:
                  const InputDecoration(counterText: '', hintText: '------'),
              onSubmitted: (_) => _verifyResetCode(),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: (_busy || _cooldown > 0)
                  ? null
                  : () => _sendResetCode(resend: true),
              child: Text(
                _cooldown > 0
                    ? 'إعادة إرسال الرمز بعد ${toArabicDigits(_cooldown)} ثانية'
                    : 'إعادة إرسال الرمز',
              ),
            ),
          ],
        _ => [
            const Text(
              'اختر كلمة مرور جديدة لحسابك',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _newPass,
              autofocus: true,
              obscureText: true,
              textDirection: TextDirection.ltr,
              decoration:
                  const InputDecoration(labelText: 'كلمة المرور الجديدة'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _newPass2,
              obscureText: true,
              textDirection: TextDirection.ltr,
              decoration:
                  const InputDecoration(labelText: 'تأكيد كلمة المرور'),
              onSubmitted: (_) => _saveNewPassword(),
            ),
          ],
      };

  List<Widget> _verifyFields() => [
        const Text(
          'أرسلنا رمز تحقق من 6 أرقام إلى بريدك',
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 6),
        Text(
          _verifyEmail,
          textAlign: TextAlign.center,
          textDirection: TextDirection.ltr,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 20),
        TextField(
          controller: _code,
          autofocus: true,
          textAlign: TextAlign.center,
          textDirection: TextDirection.ltr,
          keyboardType: TextInputType.number,
          maxLength: 6,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          style: const TextStyle(
            fontSize: 28,
            letterSpacing: 8,
            fontWeight: FontWeight.w800,
          ),
          decoration: const InputDecoration(counterText: '', hintText: '------'),
          onSubmitted: (_) => _verifyCode(),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: (_busy || _cooldown > 0) ? null : _resend,
          child: Text(
            _cooldown > 0
                ? 'إعادة إرسال الرمز بعد ${toArabicDigits(_cooldown)} ثانية'
                : 'إعادة إرسال الرمز',
          ),
        ),
      ];
}
