import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/supabase_config.dart';
import '../../../core/services/push_service.dart';
import '../../../core/theme/theme_x.dart';
import '../../../core/widgets/platform_drawer.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../data/models/app_user.dart';
import '../../../data/providers.dart';

/// بوح: أرسل رغبة (تواصل / اعتراف / صداقة / صلح) لشخص بالاسم أو اليوزر.
/// لا يعرف أحد شيئاً إلا إذا بادلك الشخص نفس الرغبة؛ عندها تُفتح بينكما
/// دردشة تلقائياً خلال 1 إلى 5 دقائق.
class BawhScreen extends ConsumerStatefulWidget {
  const BawhScreen({super.key});

  @override
  ConsumerState<BawhScreen> createState() => _BawhScreenState();
}

class _BawhScreenState extends ConsumerState<BawhScreen> {
  static const _kinds = <(String, String, IconData)>[
    ('talk', 'رغبة تواصل', Icons.chat_bubble_outline_rounded),
    ('confess', 'اعتراف', Icons.favorite_border_rounded),
    ('friend', 'صداقة', Icons.people_outline_rounded),
    ('apology', 'صلح', Icons.handshake_outlined),
  ];

  final _q = TextEditingController();
  Timer? _debounce;
  List<AppUser> _results = const [];
  AppUser? _target;
  String _kind = 'talk';
  bool _searching = false;
  bool _sending = false;
  int? _left;
  bool _hidden = false;
  bool _email = false;
  bool _push = false;
  String? _done;

  SupabaseClient get _sb => Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _q.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    if (!SupabaseConfig.isConfigured) return;
    try {
      // يحوّل حساب الزائر القادم من الويب إلى مؤقت (يُحذف تلقائياً إن لم يتطابق)
      await _sb.rpc('bawh_mark_guest');
    } catch (_) {}
    try {
      final granted = await ref.read(pushServiceProvider).isGranted();
      if (mounted) setState(() => _push = granted);
    } catch (_) {}
    try {
      final left = await _sb.rpc('bawh_left_today');
      final me = _sb.auth.currentUser?.id;
      bool hidden = false;
      if (me != null) {
        final r = await _sb
            .from('profiles')
            .select('bawh_hidden')
            .eq('id', me)
            .maybeSingle();
        hidden = (r?['bawh_hidden'] as bool?) ?? false;
      }
      if (mounted) {
        setState(() {
          _left = (left as num?)?.toInt();
          _hidden = hidden;
        });
      }
    } catch (_) {}
  }

  void _onChanged(String v) {
    _debounce?.cancel();
    if (_target != null) setState(() => _target = null);
    if (v.trim().length < 2) {
      setState(() => _results = const []);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      setState(() => _searching = true);
      try {
        final r = await ref.read(searchRepositoryProvider).people(v.trim());
        if (mounted) setState(() => _results = r.take(8).toList());
      } catch (_) {
        if (mounted) setState(() => _results = const []);
      } finally {
        if (mounted) setState(() => _searching = false);
      }
    });
  }

  Future<void> _send() async {
    final t = _target;
    if (t == null || _sending) return;
    setState(() => _sending = true);
    try {
      final r = await _sb
          .rpc('bawh_send', params: {
        'p_to': t.id,
        'p_kind': _kind,
        'p_email': _email,
      });
      final left = await _sb.rpc('bawh_left_today');
      if (!mounted) return;
      // نطلب إذن إشعارات الهاتف ليصله التطابق
      final svc = ref.read(pushServiceProvider);
      if (!await svc.isGranted()) {
        final ok = await svc.requestPermission();
        if (mounted) setState(() => _push = ok);
      }
      if (!mounted) return;
      setState(() {
        _done = r == 'matched'
            ? 'تطابقت رغبتكما! ستُفتح الدردشة تلقائياً خلال دقائق وسيصلك إشعار.'
            : 'تم إرسال رغبتك بسرية. إن بادلك الشخص نفس الرغبة ستُفتح بينكما دردشة وسيصلكما إشعار، '
                'وإلا فلن يعلم بشيء. فعّل الإشعارات لتصلك النتيجة.';
        _left = (left as num?)?.toInt();
        _target = null;
        _results = const [];
        _q.clear();
      });
    } on PostgrestException catch (e) {
      if (!mounted) return;
      final limit = e.message.contains('daily limit');
      _snack(limit
          ? 'وصلت للحد اليومي (5 رغبات). حاول غداً.'
          : 'تعذّر الإرسال، حاول مرة أخرى');
    } catch (_) {
      if (mounted) _snack('تعذّر الإرسال، حاول مرة أخرى');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _toggleHidden(bool v) async {
    setState(() => _hidden = v);
    try {
      await _sb.rpc('bawh_set_hidden', params: {'p_hidden': v});
    } catch (_) {
      if (mounted) setState(() => _hidden = !v);
    }
  }

  void _snack(String m) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(m)));

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    return Scaffold(
      appBar: AppBar(title: const Text('بوح')),
      drawer: const PlatformDrawer(current: AppPlatform.bawh),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'قل ما تريد بسرية. إذا بادلك الشخص نفس الرغبة فتحنا لكما دردشة '
            'تلقائياً، وإلا لن يعلم بشيء.',
            style: context.textStyles.bodyMedium,
          ),
          const SizedBox(height: 14),
          if (_done != null)
            Container(
              padding: const EdgeInsets.all(14),
              margin: const EdgeInsets.only(bottom: 14),
              decoration: BoxDecoration(
                color: cs.primary.withAlpha(24),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(_done!),
            ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final k in _kinds)
                ChoiceChip(
                  avatar: Icon(k.$3, size: 18),
                  label: Text(k.$2),
                  selected: _kind == k.$1,
                  onSelected: (_) => setState(() => _kind = k.$1),
                ),
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _q,
            onChanged: _onChanged,
            decoration: InputDecoration(
              hintText: 'ابحث بالاسم أو اليوزر',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _searching
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : null,
            ),
          ),
          if (_target == null)
            for (final u in _results)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: UserAvatar(user: u, radius: 20),
                title: Text(u.name),
                subtitle: Text('@${u.handle}'),
                onTap: () => setState(() {
                  _target = u;
                  _q.text = u.name;
                  _results = const [];
                  _done = null;
                }),
              ),
          if (_target != null) ...[
            const SizedBox(height: 14),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: UserAvatar(user: _target!, radius: 22),
              title: Text(_target!.name),
              subtitle: Text('@${_target!.handle}'),
            ),
            const SizedBox(height: 6),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: _email,
              onChanged: (v) => setState(() => _email = v ?? false),
              title: const Text('أبلغني أيضاً عبر الإيميل عند التطابق'),
            ),
            FilledButton(
              onPressed: _sending ? null : _send,
              child: _sending
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('أرسل بسرية'),
            ),
          ],
          if (_left != null) ...[
            const SizedBox(height: 10),
            Text('المتبقي اليوم: $_left من 5',
                style: context.textStyles.bodySmall),
          ],
          const Divider(height: 36),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(_push
                ? Icons.notifications_active_rounded
                : Icons.notifications_off_outlined),
            title: Text(_push ? 'إشعارات الهاتف مفعّلة' : 'إشعارات الهاتف غير مفعّلة'),
            subtitle: _push
                ? null
                : const Text('فعّلها ليصلك إشعار عند التطابق'),
            trailing: _push
                ? null
                : TextButton(
                    onPressed: () async {
                      final ok =
                          await ref.read(pushServiceProvider).requestPermission();
                      if (mounted) {
                        setState(() => _push = ok);
                        if (!ok) {
                          _snack('الإشعارات غير متاحة: فعّلها من إعدادات الجهاز');
                        }
                      }
                    },
                    child: const Text('تفعيل'),
                  ),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('لا أريد أن يُدرجني أحد في بوح'),
            subtitle: const Text('لن يستطيع أحد إرسال رغبة لك'),
            value: _hidden,
            onChanged: _toggleHidden,
          ),
        ],
      ),
    );
  }
}
