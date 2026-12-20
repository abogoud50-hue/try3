import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:go_router/go_router.dart';

import '../../../app_studio.dart';
import '../../../core/config/supabase_config.dart';
import '../../../core/router/app_router.dart';
import '../../../core/widgets/elastic_nav.dart';
import '../../../core/services/push_service.dart';
import '../../../core/theme/theme_x.dart';
import '../../../core/utils/time_ago.dart';
import '../../../core/widgets/app_logo.dart';
import '../../../core/widgets/platform_drawer.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../data/models/app_user.dart';
import '../../../data/providers.dart';

/// بوح: أرسل رغبة (اشتقت لك / تواصل / اعتراف) لشخص بالاسم أو اليوزر.
/// لا يعرف أحد شيئاً إلا إذا بادلك الشخص نفس الرغبة؛ عندها تُفتح بينكما
/// دردشة تلقائياً خلال 1 إلى 5 دقائق.
class BawhScreen extends ConsumerStatefulWidget {
  const BawhScreen({super.key});

  @override
  ConsumerState<BawhScreen> createState() => _BawhScreenState();
}

class _BawhScreenState extends ConsumerState<BawhScreen> {
  static const _kinds = <(String, String, IconData)>[
    ('miss', 'اشتقت لك', Icons.favorite_border_rounded),
    ('talk', 'رغبة في التواصل', Icons.chat_bubble_outline_rounded),
    ('confess', 'اعتراف', Icons.edit_note_rounded),
  ];

  /// أسماء كل الأنواع (تشمل القديمة لعرض السجل).
  static const _kindNames = {
    'miss': 'اشتقت لك',
    'talk': 'رغبة في التواصل',
    'confess': 'اعتراف',
    'friend': 'صداقة',
    'apology': 'صلح',
  };

  final _note = TextEditingController();
  final _sentTick = ValueNotifier<int>(0);

  final _q = TextEditingController();
  Timer? _debounce;
  List<AppUser> _results = const [];
  AppUser? _target;
  String _kind = 'miss';
  bool _searching = false;
  bool _sending = false;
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
    _note.dispose();
    _alias.dispose();
    _bio.dispose();
    _sentTick.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    if (!SupabaseConfig.isConfigured) return;
    try {
      // يحوّل حساب الزائر القادم من الويب إلى مؤقت (يُحذف تلقائياً إن لم يتطابق)
      await _sb.rpc('bawh_mark_guest');
    } catch (_) {}
    try {
      final me = _sb.auth.currentUser?.id;
      if (me != null) {
        final r = await _sb
            .from('profiles')
            .select('bawh_alias,bawh_bio')
            .eq('id', me)
            .maybeSingle();
        if (mounted && r != null) {
          _alias.text = (r['bawh_alias'] as String?) ?? '';
          _bio.text = (r['bawh_bio'] as String?) ?? '';
        }
      }
    } catch (_) {}
    try {
      final granted = await ref.read(pushServiceProvider).isGranted();
      if (mounted) setState(() => _push = granted);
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
    final note = _note.text.trim();
    if (_kind == 'confess' && note.isEmpty) {
      _snack('اكتب اعترافك أولاً');
      return;
    }
    setState(() => _sending = true);
    try {
      await _sb.rpc('bawh_send', params: {
        'p_to': t.id,
        'p_kind': _kind,
        'p_email': _email,
        if (_kind == 'confess') 'p_note': note,
      });
      if (!mounted) return;
      // نطلب إذن إشعارات الهاتف ليصله التطابق
      final svc = ref.read(pushServiceProvider);
      if (!await svc.isGranted()) {
        final ok = await svc.requestPermission();
        if (mounted) setState(() => _push = ok);
      }
      if (!mounted) return;
      setState(() {
        _done = 'تم إرسال الرغبة';
        _target = null;
        _results = const [];
        _q.clear();
        _note.clear();
      });
      _sentTick.value++;
    } on PostgrestException catch (e) {
      if (!mounted) return;
      final limit = e.message.contains('daily limit');
      _snack(limit
          ? 'لقد أرسلت رغبات بشكل متكرر اليوم، حاول غداً من فضلك'
          : 'تعذّر الإرسال، حاول مرة أخرى');
    } catch (_) {
      if (mounted) _snack('تعذّر الإرسال، حاول مرة أخرى');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _snack(String m) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(m)));

  Widget _kindCard(BuildContext context, (String, String, IconData) k) {
    final cs = context.colors;
    final sel = _kind == k.$1;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: sel ? cs.primary.withAlpha(26) : cs.onSurface.withAlpha(12),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => setState(() => _kind = k.$1),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            child: Row(
              children: [
                Icon(k.$3, color: sel ? cs.primary : null),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(k.$2,
                      style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: sel ? cs.primary : null)),
                ),
                if (sel) Icon(Icons.check_circle_rounded, color: cs.primary),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _sendTab(BuildContext context) {
    final cs = context.colors;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'قد يكون شخص ما في هذا الكون مد حبل وصله إليك',
          textAlign: TextAlign.center,
          style: context.textStyles.titleMedium
              ?.copyWith(fontWeight: FontWeight.w800, height: 1.7),
        ),
        const SizedBox(height: 16),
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
        for (final k in _kinds) _kindCard(context, k),
        if (_kind == 'confess') ...[
          const SizedBox(height: 4),
          TextField(
            controller: _note,
            minLines: 3,
            maxLines: 6,
            maxLength: 500,
            decoration: const InputDecoration(hintText: 'دوّن اعترافك هنا'),
          ),
        ],
        const SizedBox(height: 10),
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
      ],
    );
  }

  final _navKeys = List.generate(3, (_) => GlobalKey());
  int _tab = 1;
  final _alias = TextEditingController();
  final _bio = TextEditingController();
  bool _savingProfile = false;

  Future<void> _saveProfile() async {
    final me = _sb.auth.currentUser?.id;
    if (me == null || _savingProfile) return;
    setState(() => _savingProfile = true);
    try {
      await _sb.from('profiles').update({
        'bawh_alias': _alias.text.trim(),
        'bawh_bio': _bio.text.trim(),
      }).eq('id', me);
      _snack('تم الحفظ');
    } catch (_) {
      _snack('تعذّر الحفظ، تأكد من تنفيذ update42.sql');
    } finally {
      if (mounted) setState(() => _savingProfile = false);
    }
  }

  Widget _profileTab(BuildContext context) {
    final cs = context.colors;
    final profile = ref.watch(myProfileProvider).valueOrNull;
    final AppUser fallback = ref.watch(currentUserProvider);
    final AppUser me = profile != null ? profile.user : fallback;
    final cover = profile?.coverUrl;
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        SizedBox(
          height: 190,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                bottom: 40,
                child: cover != null && cover.isNotEmpty
                    ? Image.network(cover,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) =>
                            DecoratedBox(decoration: BoxDecoration(gradient: context.brand)))
                    : DecoratedBox(
                        decoration: BoxDecoration(gradient: context.brand)),
              ),
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: Center(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                          color: Theme.of(context).scaffoldBackgroundColor,
                          width: 4),
                    ),
                    child: UserAvatar(user: me, radius: 44),
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(me.name,
                  textAlign: TextAlign.center,
                  style: context.textStyles.titleLarge
                      ?.copyWith(fontWeight: FontWeight.w800)),
              if (me.handle.isNotEmpty)
                Text('@${me.handle}',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: context.muted)),
              const SizedBox(height: 18),
              TextField(
                controller: _alias,
                maxLength: 30,
                decoration: const InputDecoration(
                  labelText: 'اسم مستعار',
                  prefixIcon: Icon(Icons.theater_comedy_outlined),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _bio,
                maxLength: 150,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(labelText: 'النبذة'),
              ),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: _savingProfile ? null : _saveProfile,
                child: _savingProfile
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text('حفظ'),
              ),
              const Divider(height: 32),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  _push
                      ? Icons.notifications_active_rounded
                      : Icons.notifications_off_outlined,
                  color: cs.primary,
                ),
                title: Text(_push
                    ? 'إشعارات الهاتف مفعّلة'
                    : 'إشعارات الهاتف غير مفعّلة'),
                subtitle:
                    _push ? null : const Text('فعّلها ليصلك إشعار عند التطابق'),
                trailing: _push
                    ? null
                    : TextButton(
                        onPressed: () async {
                          final ok = await ref
                              .read(pushServiceProvider)
                              .requestPermission();
                          if (mounted) {
                            setState(() => _push = ok);
                            if (!ok) {
                              _snack(
                                  'الإشعارات غير متاحة: فعّلها من إعدادات الجهاز');
                            }
                          }
                        },
                        child: const Text('تفعيل'),
                      ),
              ),
              OutlinedButton(
                onPressed: () => context.go(AppRoutes.profile),
                child: const Text('فتح ملفي في نديم'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// زر المنتصف: قلب داخل دائرة بارزة مع علامة +.
  Widget _centerButton(BuildContext context) {
    final cs = context.colors;
    return Container(
      width: 54,
      height: 54,
      decoration: BoxDecoration(
        gradient: context.brand,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: cs.primary.withAlpha(90),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Icon(Icons.favorite_rounded, size: 30, color: cs.onPrimary),
          Icon(Icons.add_rounded, size: 16, color: cs.primary),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        // نفس تنسيق شريط نديم: الشعار والاسم بنفس الحجم، وتحت «بوح» اسم NADIM.
        leading: Builder(
          builder: (ctx) => IconButton(
            tooltip: 'القائمة',
            icon: const Icon(Icons.menu_rounded),
            onPressed: () => Scaffold.of(ctx).openDrawer(),
          ),
        ),
        leadingWidth: 48,
        titleSpacing: 4,
        toolbarHeight: AppLogo.barHeight(AppStudio.config.value),
        title: const BawhLogo(
            size: AppLogo.barSize, showWordmark: true, studio: true),
      ),
      drawer: const PlatformDrawer(current: AppPlatform.bawh),
      body: IndexedStack(
        index: _tab,
        children: [
          _SentTab(tick: _sentTick, kindNames: _kindNames),
          _sendTab(context),
          _profileTab(context),
        ],
      ),
      bottomNavigationBar: ElasticNav(
        selected: _tab,
        keys: _navKeys,
        bar: NavigationBar(
          backgroundColor: Colors.transparent,
          indicatorColor: Colors.transparent,
          overlayColor: const WidgetStatePropertyAll(Colors.transparent),
          indicatorShape: const RoundedRectangleBorder(),
          selectedIndex: _tab,
          onDestinationSelected: (i) => setState(() => _tab = i),
          destinations: [
            NavigationDestination(
              icon: SizedBox(
                  key: _navKeys[0],
                  child: const Icon(Icons.history_rounded)),
              label: 'رغباتي المرسلة',
            ),
            NavigationDestination(
              icon: SizedBox(key: _navKeys[1], child: _centerButton(context)),
              label: '',
            ),
            NavigationDestination(
              icon: SizedBox(
                  key: _navKeys[2],
                  child: const Icon(Icons.person_rounded)),
              label: 'ملفي الشخصي',
            ),
          ],
        ),
      ),
    );
  }
}

/// سجل الرغبات المرسلة: متطابقة أو بلا تطابق بعد، بلا إمكانية إلغاء.
class _SentTab extends StatefulWidget {
  const _SentTab({required this.tick, required this.kindNames});

  final ValueNotifier<int> tick;
  final Map<String, String> kindNames;

  @override
  State<_SentTab> createState() => _SentTabState();
}

class _SentTabState extends State<_SentTab> {
  List<Map<String, dynamic>>? _rows;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    widget.tick.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    widget.tick.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    if (!SupabaseConfig.isConfigured) {
      setState(() => _rows = const []);
      return;
    }
    try {
      final r = await Supabase.instance.client.rpc('bawh_my_wishes');
      if (!mounted) return;
      setState(() {
        _rows = [for (final e in r as List) Map<String, dynamic>.from(e as Map)];
        _failed = false;
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    if (_rows == null) {
      return Center(
        child: _failed
            ? const Text('تعذّر تحميل الرغبات')
            : const CircularProgressIndicator(),
      );
    }
    if (_rows!.isEmpty) {
      return Center(
          child: Text('لا رغبات مرسلة بعد',
              style: TextStyle(color: context.muted)));
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        itemCount: _rows!.length,
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (context, i) {
          final r = _rows![i];
          final matched = r['matched'] == true;
          final user = AppUser(
            id: r['to_id'] as String,
            name: (r['name'] as String?) ?? 'مستخدم',
            handle: (r['handle'] as String?) ?? '',
            colorValue: (r['color_value'] as num?)?.toInt() ?? 0xFF6C63FF,
          );
          final note = (r['note'] as String?)?.trim() ?? '';
          return ListTile(
            contentPadding: EdgeInsets.zero,
            leading: UserAvatar(user: user, radius: 20),
            title: Text(user.name),
            subtitle: Text([
              widget.kindNames[r['kind']] ?? '',
              timeAgoAr(DateTime.parse(r['created_at'] as String).toLocal()),
              if (note.isNotEmpty) note,
            ].join(' · ')),
            trailing: Text(
              matched ? 'تم التطابق' : 'بلا تطابق بعد',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: matched ? cs.primary : context.muted,
              ),
            ),
          );
        },
      ),
    );
  }
}
