import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app_studio.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/theme_x.dart';
import '../../../core/utils/arabic_numbers.dart';
import '../../../core/utils/ui.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../data/providers.dart';
import '../../../core/config/supabase_config.dart';
import '../../../core/router/app_router.dart';
import '../../../data/supabase/auth_actions.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(currentUserProvider);
    final background = Theme.of(context).scaffoldBackgroundColor;

    return Scaffold(
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                height: 170,
                decoration: const BoxDecoration(
                  gradient: AppColors.brand,
                  borderRadius:
                      BorderRadius.vertical(bottom: Radius.circular(32)),
                ),
                child: SafeArea(
                  child: Align(
                    alignment: AlignmentDirectional.topEnd,
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: IconButton(
                        onPressed: () => showSoon(context, 'الإعدادات'),
                        icon: const Icon(Icons.settings_outlined,
                            color: Colors.white),
                      ),
                    ),
                  ),
                ),
              ),
              PositionedDirectional(
                bottom: -48,
                start: 20,
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration:
                      BoxDecoration(shape: BoxShape.circle, color: background),
                  child: UserAvatar(user: me, radius: 44),
                ),
              ),
            ],
          ),
          const SizedBox(height: 60),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  me.name,
                  style: context.textStyles.headlineSmall
                      ?.copyWith(fontWeight: FontWeight.w900),
                ),
                Text(
                  '@${me.handle}',
                  textDirection: TextDirection.ltr,
                  style: TextStyle(color: context.muted),
                ),
                const SizedBox(height: 10),
                Text(me.bio, style: context.textStyles.bodyLarge),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => showSoon(context, 'تعديل الملف'),
                        child: const Text('تعديل الملف الشخصي'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                          minimumSize: const Size(52, 46)),
                      onPressed: () => showSoon(context, 'مشاركة الملف'),
                      child: const Icon(Icons.ios_share_rounded, size: 20),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  decoration: BoxDecoration(
                    color: context.colors.surface,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: context.hairline),
                  ),
                  child: Row(
                    children: [
                      _Stat(value: 0, label: 'منشورات'),
                      _Stat(value: 0, label: 'متابِعون'),
                      _Stat(value: 0, label: 'يتابع'),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  decoration: BoxDecoration(
                    color: context.colors.surface,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: context.hairline),
                  ),
                  child: Column(
                    children: [
                      _SettingTile(
                        icon: Icons.notifications_none_rounded,
                        title: 'الإشعارات',
                        onTap: () => showSoon(context, 'إعدادات الإشعارات'),
                      ),
                      const Divider(indent: 56),
                      _SettingTile(
                        icon: Icons.lock_outline_rounded,
                        title: 'الخصوصية والأمان',
                        onTap: () => showSoon(context, 'الخصوصية'),
                      ),
                      const Divider(indent: 56),
                      _SettingTile(
                        icon: Icons.help_outline_rounded,
                        title: 'المساعدة والدعم',
                        onTap: () => showSoon(context, 'المساعدة'),
                      ),
                      const Divider(indent: 56),
                      ValueListenableBuilder<AppCfg>(
                        valueListenable: AppStudio.config,
                        builder: (context, cfg, _) => _SettingTile(
                          icon: Icons.info_outline_rounded,
                          title: 'عن ${cfg.appName}',
                          onTap: () => showAboutDialog(
                            context: context,
                            applicationName: '${cfg.appName} – ${cfg.appNameEn}',
                            applicationVersion: AppConstants.version,
                          ),
                        ),
                      ),
                      if (SupabaseConfig.isConfigured) ...[
                        const Divider(indent: 56),
                        _SettingTile(
                          icon: Icons.logout_rounded,
                          title: 'تسجيل الخروج',
                          onTap: () async {
                            await signOutAndReset(ref);
                            if (context.mounted) context.go(AppRoutes.welcome);
                          },
                        ),
                      ],
                      if (kEnableStudio) ...[
                        const Divider(indent: 56),
                        _SettingTile(
                          icon: Icons.brush_rounded,
                          title: 'استوديو التخصيص',
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const StudioEditor()),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 32),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});

  final int value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(
            compactCount(value),
            style: context.textStyles.titleLarge
                ?.copyWith(fontWeight: FontWeight.w900),
          ),
          Text(label,
              style: context.textStyles.labelMedium
                  ?.copyWith(color: context.muted)),
        ],
      ),
    );
  }
}

class _SettingTile extends StatelessWidget {
  const _SettingTile({
    required this.icon,
    required this.title,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon, color: context.colors.primary),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
      trailing: Icon(Icons.chevron_left_rounded, color: context.muted),
      onTap: onTap,
    );
  }
}
