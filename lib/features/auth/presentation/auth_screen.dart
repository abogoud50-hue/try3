import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/router/app_router.dart';
import '../../../core/utils/arabic_numbers.dart';
import '../../../core/widgets/maram_logo.dart';
import '../../../data/providers.dart';

const _months = [
  'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
  'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر',
];

final _namePartRe = RegExp(r'^(?:[\u0621-\u064A]+|[A-Za-z]+)$');
final _handleRe = RegExp(r'^[A-Za-z0-9]{3,20}$');

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key, this.startInLogin = false});

  final bool startInLogin;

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

  bool _busy = false;
  String? _msg;

  static const _stepTitles = [
    'ما اسمك؟',
    'تاريخ ميلادك',
    'اختر اسم المستخدم',
    'اربط حسابك بالبريد الإلكتروني',
  ];

  @override
  void dispose() {
    for (final c in [_first, _second, _third, _handle, _email, _ident, _pass]) {
      c.dispose();
    }
    super.dispose();
  }

  void _err(String m) => setState(() => _msg = m);

  String get _fullName => [_first.text, _second.text, _third.text]
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .join(' ');

  // ───────────── التنقل بين خطوات إنشاء الحساب ─────────────
  Future<void> _next() async {
    setState(() => _msg = null);
    switch (_step) {
      case 0:
        final a = _first.text.trim();
        final b = _second.text.trim();
        final c = _third.text.trim();
        if (!_namePartRe.hasMatch(a) || !_namePartRe.hasMatch(c)) {
          return _err('أدخل الاسم الأول والثالث بحروف عربية أو إنجليزية فقط');
        }
        if (b.isNotEmpty && !_namePartRe.hasMatch(b)) {
          return _err('الاسم الثاني: حروف عربية أو إنجليزية فقط');
        }
        setState(() => _step = 1);
      case 1:
        final y = _year, m = _month, d = _day;
        if (y == null || m == null || d == null) {
          return _err('اختر السنة والشهر واليوم');
        }
        final now = DateTime.now();
        var age = now.year - y;
        if (now.month < m || (now.month == m && now.day < d)) age--;
        if (age < 13) return _err('يجب ألا يقل عمرك عن 13 سنة');
        setState(() => _step = 2);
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
            setState(() => _step = 3);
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
    if (!email.contains('@') || !email.contains('.')) {
      return _err('أدخل بريداً إلكترونياً صحيحاً');
    }
    if (pass.length < 6) return _err('كلمة المرور 6 أحرف على الأقل');

    final mm = _month!.toString().padLeft(2, '0');
    final dd = _day!.toString().padLeft(2, '0');
    setState(() => _busy = true);
    try {
      final res = await Supabase.instance.client.auth.signUp(
        email: email,
        password: pass,
        data: {
          'name': _fullName,
          'handle': _handle.text.trim().toLowerCase(),
          'birth_date': '$_year-$mm-$dd',
        },
      );
      if (res.session == null) {
        if (!mounted) return;
        setState(() {
          _login = true;
          _ident.text = email;
          _msg = 'تم إنشاء الحساب. فعّل بريدك ثم سجّل الدخول.';
        });
        return;
      }
      ref.invalidate(currentUserProvider);
      if (mounted) context.go(AppRoutes.home);
    } on AuthException catch (e) {
      _err(_authMessage(e));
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
      return _err('أدخل البريد أو اسم المستخدم وكلمة المرور');
    }
    setState(() {
      _busy = true;
      _msg = null;
    });
    final sb = Supabase.instance.client;
    try {
      var email = ident;
      if (!ident.contains('@')) {
        final r = await sb.rpc('login_email_for', params: {'identifier': ident});
        if (r is! String || r.isEmpty) {
          _err('بيانات الدخول غير صحيحة');
          return;
        }
        email = r;
      }
      await sb.auth.signInWithPassword(email: email, password: pass);
      ref.invalidate(currentUserProvider);
      if (mounted) context.go(AppRoutes.home);
    } on AuthException catch (e) {
      _err(_authMessage(e));
    } catch (_) {
      _err('حدث خطأ، حاول مرة أخرى');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _authMessage(AuthException e) {
    final m = e.message.toLowerCase();
    if (m.contains('already')) return 'هذا البريد مسجّل مسبقاً';
    if (m.contains('confirm')) return 'فعّل بريدك الإلكتروني أولاً';
    if (m.contains('invalid')) return 'بيانات الدخول غير صحيحة';
    return e.message;
  }

  // ───────────── الواجهة ─────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const MaramLogo(size: 32, showWordmark: false),
            const SizedBox(width: 10),
            Text(_login ? 'تسجيل الدخول' : 'إنشاء حساب'),
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          if (_login) ..._loginFields() else ..._signupFields(),
          if (_msg != null) ...[
            const SizedBox(height: 14),
            Text(_msg!, textAlign: TextAlign.center),
          ],
          const SizedBox(height: 20),
          _buttons(),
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

  Widget _buttons() {
    final spinner = const SizedBox(
      width: 20,
      height: 20,
      child: CircularProgressIndicator(strokeWidth: 2),
    );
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
                : Text(_step == 3 ? 'إنشاء الحساب' : 'التالي'),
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
            labelText: 'البريد الإلكتروني أو اسم المستخدم',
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
      ];

  List<Widget> _signupFields() {
    return [
      LinearProgressIndicator(value: (_step + 1) / 4),
      const SizedBox(height: 8),
      Text(
        'الخطوة ${toArabicDigits(_step + 1)} من ${toArabicDigits(4)}',
        style: Theme.of(context).textTheme.labelMedium,
      ),
      const SizedBox(height: 16),
      Text(
        _stepTitles[_step],
        style: Theme.of(context)
            .textTheme
            .titleLarge
            ?.copyWith(fontWeight: FontWeight.w900),
      ),
      const SizedBox(height: 16),
      ...switch (_step) {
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
            maxLength: 20,
            decoration: InputDecoration(labelText: label, counterText: ''),
          ),
        );
    return [
      field(_first, 'الاسم الأول'),
      field(_second, 'الاسم الثاني (اختياري)'),
      field(_third, 'الاسم الثالث'),
      Text('حروف عربية أو إنجليزية فقط',
          style: Theme.of(context).textTheme.bodySmall),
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
    ];
  }

  List<Widget> _handleStep() => [
        TextField(
          controller: _handle,
          textDirection: TextDirection.ltr,
          maxLength: 20,
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9]')),
          ],
          decoration: const InputDecoration(
            labelText: 'اسم المستخدم',
            helperText: 'حروف إنجليزية وأرقام فقط، من 3 إلى 20',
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
          onSubmitted: (_) => _next(),
        ),
      ];
}
