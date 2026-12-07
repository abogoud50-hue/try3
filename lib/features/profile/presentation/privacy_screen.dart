import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/theme/theme_x.dart';
import '../../../data/providers.dart';
import 'friend_requests_screen.dart';
import '../../../core/icons/app_icons.dart';

class PrivacyScreen extends ConsumerStatefulWidget {
  const PrivacyScreen({super.key});

  @override
  ConsumerState<PrivacyScreen> createState() => _PrivacyScreenState();
}

class _PrivacyScreenState extends ConsumerState<PrivacyScreen> {
  bool _private = false;
  String _avatarVis = 'public';
  String _coverVis = 'public';
  bool _loaded = false;
  bool? _hideGender; // null: غير متاح (لم يُشغَّل update20.sql)
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
    _loadGender();
  }

  Future<void> _loadGender() async {
    try {
      final sb = Supabase.instance.client;
      final r = await sb
          .from('profile_private')
          .select('hide_gender')
          .eq('id', sb.auth.currentUser!.id)
          .single();
      if (mounted) setState(() => _hideGender = r['hide_gender'] == true);
    } catch (_) {}
  }

  Future<void> _setHideGender(bool v) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _hideGender = v);
    try {
      await Supabase.instance.client
          .rpc('set_hide_gender', params: {'v': v});
    } catch (_) {
      if (mounted) setState(() => _hideGender = !v);
      messenger.showSnackBar(
          const SnackBar(content: Text('تعذّر حفظ الإعداد')));
    }
  }

  Future<void> _load() async {
    try {
      final p = await ref.read(myProfileProvider.future);
      if (!mounted) return;
      setState(() {
        _private = p.isPrivate;
        _avatarVis = p.avatarVisibility;
        _coverVis = p.coverVisibility;
        _loaded = true;
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _save({
    bool? isPrivate,
    String? avatar,
    String? cover,
  }) async {
    final old = (_private, _avatarVis, _coverVis);
    setState(() {
      if (isPrivate != null) _private = isPrivate;
      if (avatar != null) _avatarVis = avatar;
      if (cover != null) _coverVis = cover;
    });
    try {
      await ref.read(profileRepositoryProvider).updatePrivacy(
            isPrivate: isPrivate,
            avatarVisibility: avatar,
            coverVisibility: cover,
          );
      ref.invalidate(myProfileProvider);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _private = old.$1;
        _avatarVis = old.$2;
        _coverVis = old.$3;
      });
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('تعذّر حفظ الإعداد، تأكد من تنفيذ update7.sql')),
        );
    }
  }

  Widget _visibility(String title, String value, ValueChanged<String> onChanged) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(
                value: 'public',
                icon: AppIcon(Icons.public_rounded),
                label: Text('الجميع'),
              ),
              ButtonSegment(
                value: 'friends',
                icon: AppIcon(Icons.group_rounded),
                label: Text('الأصدقاء'),
              ),
            ],
            selected: {value},
            onSelectionChanged: (v) => onChanged(v.first),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الخصوصية والأمان')),
      body: !_loaded
          ? Center(
              child: _failed
                  ? const Text('تعذّر تحميل الإعدادات')
                  : const CircularProgressIndicator(),
            )
          : ListView(
              children: [
                SwitchListTile(
                  value: _private,
                  onChanged: (v) => _save(isPrivate: v),
                  title: const Text('حساب خاص',
                      style: TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: const Text(
                      'لا يرى منشوراتك وغلافك إلا من يرسل طلب صداقة وتقبله.'),
                ),
                if (_hideGender != null)
                  SwitchListTile(
                    value: _hideGender!,
                    onChanged: _setHideGender,
                    title: const Text('إخفاء جنسي',
                        style: TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: const Text(
                        'تظهر إشعاراتي للآخرين بالصيغة العامة.'),
                  ),
                const Divider(height: 24),
                _visibility('من يرى صورتي الشخصية؟', _avatarVis,
                    (v) => _save(avatar: v)),
                _visibility(
                    'من يرى صورة الغلاف؟', _coverVis, (v) => _save(cover: v)),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: Text(
                    'المنشورات: تختار من يراها لكل منشور عند النشر (للجميع أو الأصدقاء). '
                    'وإذا كان حسابك خاصاً فجميع منشوراتك للأصدقاء فقط.',
                    style: TextStyle(color: context.muted, height: 1.6),
                  ),
                ),
                const Divider(height: 24),
                ListTile(
                  leading: const AppIcon(Icons.group_add_outlined),
                  title: const Text('طلبات الصداقة'),
                  trailing: const AppIcon(Icons.chevron_left_rounded),
                  onTap: () => Navigator.of(context, rootNavigator: true).push(
                    MaterialPageRoute(
                        builder: (_) => const FriendRequestsScreen()),
                  ),
                ),
              ],
            ),
    );
  }
}
