import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../app_studio.dart';
import '../../../core/config/supabase_config.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/icons/app_icons.dart';
import '../../../core/router/app_router.dart';
import '../../../core/services/owner_service.dart';
import '../../../core/theme/theme_controller.dart';
import '../../../core/theme/theme_x.dart';
import '../../../core/utils/ui.dart';
import '../../../data/providers.dart';
import '../../../data/supabase/account_store.dart';
import '../../../data/supabase/auth_actions.dart';
import '../../owner/owner_screen.dart';
import '../../profile/presentation/edit_profile_screen.dart';
import '../../profile/presentation/friend_requests_screen.dart';
import '../../profile/presentation/privacy_screen.dart';

/// الإعدادات العامة، وفيها قسم «الحساب» المستقل.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<bool> _confirm(BuildContext context, String title, String body,
      {String ok = 'تأكيد', bool danger = false}) async {
    final r = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: const Text('إلغاء')),
          FilledButton(
            style: danger
                ? FilledButton.styleFrom(
                    backgroundColor: Theme.of(d).colorScheme.error)
                : null,
            onPressed: () => Navigator.pop(d, true),
            child: Text(ok),
          ),
        ],
      ),
    );
    return r == true;
  }

  Future<void> _exit(BuildContext context, WidgetRef ref, String? id) async {
    final router = GoRouter.of(context);
    await AccountStore.remove(id);
    await signOutAndReset(ref);
    router.go(AppRoutes.welcome);
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final id = Supabase.instance.client.auth.currentUser?.id;
    try {
      await Supabase.instance.client.rpc('delete_my_account');
    } catch (_) {
      messenger.showSnackBar(const SnackBar(
          content: Text('تعذّر حذف الحساب، تأكد من تنفيذ update40.sql')));
      return;
    }
    if (context.mounted) await _exit(context, ref, id);
  }

  Future<void> _deactivate(BuildContext context, WidgetRef ref) async {
    const options = {
      15: '15 يوماً',
      30: 'شهر',
      90: '3 أشهر',
      180: '6 أشهر',
      365: '12 شهراً',
    };
    var days = 15;
    final pass = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, set) => AlertDialog(
          title: const Text('إيقاف التنشيط مؤقتاً'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                    'يُخفى حسابك من البحث والاقتراحات، ويظهر لأصدقائك ومتابعيك ومحادثاتك كـ «حساب غير نشط». اختر المدة:'),
                for (final e in options.entries)
                  RadioListTile<int>(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: e.key,
                    groupValue: days,
                    title: Text(e.value),
                    onChanged: (v) => set(() => days = v!),
                  ),
                TextField(
                  controller: pass,
                  obscureText: true,
                  decoration: const InputDecoration(hintText: 'كلمة المرور'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(d, false),
                child: const Text('إلغاء')),
            FilledButton(
                onPressed: () => Navigator.pop(d, true),
                child: const Text('إيقاف')),
          ],
        ),
      ),
    );
    final password = pass.text;
    pass.dispose();
    if (ok != true || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final sb = Supabase.instance.client;
    final id = sb.auth.currentUser?.id;
    final email = sb.auth.currentUser?.email;
    try {
      if (email == null || password.isEmpty) throw const AuthException('x');
      await sb.auth.signInWithPassword(email: email, password: password);
    } catch (_) {
      messenger.showSnackBar(
          const SnackBar(content: Text('كلمة المرور غير صحيحة')));
      return;
    }
    try {
      await sb.rpc('deactivate_account', params: {'p_days': days});
    } catch (_) {
      messenger.showSnackBar(const SnackBar(
          content: Text('تعذّر إيقاف الحساب، تأكد من تنفيذ update40.sql')));
      return;
    }
    if (context.mounted) await _exit(context, ref, id);
  }

  Future<void> _switchSheet(BuildContext context, WidgetRef ref) async {
    final saved = await AccountStore.all();
    if (!context.mounted) return;
    final me = Supabase.instance.client.auth.currentUser?.id;
    final router = GoRouter.of(context);
    final messenger = ScaffoldMessenger.of(context);
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final a in saved)
              ListTile(
                leading: const AppIcon(Icons.account_circle_outlined),
                title: Text(a.name),
                subtitle: a.handle.isEmpty ? null : Text('@${a.handle}'),
                trailing:
                    a.id == me ? const AppIcon(Icons.check_rounded) : null,
                onTap: () async {
                  Navigator.pop(sheet);
                  if (a.id == me) return;
                  if (!await AccountStore.switchTo(a)) {
                    messenger.showSnackBar(const SnackBar(
                        content: Text('انتهت صلاحية الحساب، سجّل الدخول من جديد')));
                    return;
                  }
                  if (await AccountStore.isDeactivated()) {
                    await AccountStore.remove(a.id);
                    await Supabase.instance.client.auth.signOut();
                    ref.invalidate(currentUserProvider);
                    messenger.showSnackBar(const SnackBar(
                        content: Text('هذا الحساب موقوف مؤقتاً')));
                    router.go(AppRoutes.welcome);
                    return;
                  }
                  ref.invalidate(currentUserProvider);
                  router.go(AppRoutes.home);
                },
              ),
            if (saved.length < AccountStore.max)
              ListTile(
                leading: const AppIcon(Icons.person_add_alt_1_rounded),
                title: const Text('إضافة حساب'),
                onTap: () {
                  Navigator.pop(sheet);
                  router.push('${AppRoutes.auth}?login=1&add=1');
                },
              )
            else
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text('وصلت للحد الأقصى: 3 حسابات'),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = context.colors;
    Widget header(String t) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 6),
          child: Text(t,
              style: TextStyle(
                  color: cs.primary, fontWeight: FontWeight.w800)),
        );
    Widget tile(IconData i, String t, VoidCallback onTap,
            {bool danger = false}) =>
        ListTile(
          leading: AppIcon(i, color: danger ? cs.error : null),
          title: Text(t, style: danger ? TextStyle(color: cs.error) : null),
          trailing: const AppIcon(Icons.chevron_left_rounded),
          onTap: onTap,
        );
    void push(Widget w) => Navigator.of(context, rootNavigator: true)
        .push(MaterialPageRoute(builder: (_) => w));
    final live = SupabaseConfig.isConfigured;

    return Scaffold(
      appBar: AppBar(title: const Text('الإعدادات')),
      body: ListView(
        children: [
          header('عام'),
          ValueListenableBuilder<ThemeMode>(
            valueListenable: ThemeController.mode,
            builder: (_, m, __) => tile(
              ThemeController.icon(m),
              'المظهر: ${ThemeController.label(m)}',
              () => showDialog<void>(
                context: context,
                builder: (ctx) => SimpleDialog(
                  title: const Text('المظهر'),
                  children: [
                    for (final t in ThemeMode.values)
                      ListTile(
                        leading: AppIcon(ThemeController.icon(t)),
                        title: Text(ThemeController.label(t)),
                        trailing:
                            m == t ? const AppIcon(Icons.check_rounded) : null,
                        onTap: () {
                          ThemeController.set(t);
                          Navigator.pop(ctx);
                        },
                      ),
                  ],
                ),
              ),
            ),
          ),
          tile(Icons.notifications_none_rounded, 'الإشعارات',
              () => showSoon(context, 'إعدادات الإشعارات')),
          tile(Icons.lock_outline_rounded, 'الخصوصية والأمان',
              () => push(const PrivacyScreen())),
          tile(Icons.group_add_outlined, 'طلبات الصداقة',
              () => push(const FriendRequestsScreen())),
          tile(Icons.help_outline_rounded, 'المساعدة والدعم',
              () => showSoon(context, 'المساعدة')),
          tile(Icons.info_outline_rounded, 'عن ${AppStudio.config.value.appName}',
              () => showAboutDialog(
                    context: context,
                    applicationName:
                        '${AppStudio.config.value.appName} – ${AppStudio.config.value.appNameEn}',
                    applicationVersion: AppConstants.version,
                  )),
          FutureBuilder<bool>(
            future: checkOwner(),
            builder: (_, snap) => snap.data != true
                ? const SizedBox.shrink()
                : tile(Icons.admin_panel_settings_outlined, 'لوحة المالك',
                    () => push(const OwnerScreen())),
          ),
          header('الحساب'),
          if (live)
            tile(Icons.swap_horiz_rounded, 'تبديل الحساب',
                () => _switchSheet(context, ref)),
          tile(Icons.manage_accounts_outlined, 'إدارة بيانات الحساب',
              () => push(const EditProfileScreen())),
          if (live)
            tile(Icons.pause_circle_outline_rounded, 'إيقاف تنشيط الحساب مؤقتاً',
                () => _deactivate(context, ref)),
          if (live)
            tile(Icons.delete_forever_outlined, 'حذف الحساب نهائياً', () async {
              if (!await _confirm(context, 'حذف الحساب نهائياً',
                  'سيتم حذف حسابك وبياناتك ولا يمكن التراجع عن ذلك.',
                  ok: 'حذف نهائي', danger: true)) return;
              if (context.mounted) await _delete(context, ref);
            }, danger: true),
          if (live)
            tile(Icons.logout_rounded, 'تسجيل الخروج', () async {
              await _exit(context, ref,
                  Supabase.instance.client.auth.currentUser?.id);
            }),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
