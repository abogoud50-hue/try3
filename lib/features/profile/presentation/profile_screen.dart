import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app_studio.dart';
import '../../../core/config/supabase_config.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/theme_x.dart';
import '../../../core/utils/arabic_numbers.dart';
import '../../../core/utils/ui.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../data/providers.dart';
import '../../../data/supabase/auth_actions.dart';
import '../../home/presentation/widgets/post_card.dart';
import '../application/my_posts_notifier.dart';
import 'edit_profile_screen.dart';

const _months = [
  'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
  'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر',
];

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  int _tab = 0;

  Future<void> _refresh() async {
    ref.invalidate(myProfileProvider);
    ref.invalidate(myPostsProvider);
    try {
      await ref.read(myProfileProvider.future);
    } catch (_) {}
  }

  Future<void> _edit() async {
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const EditProfileScreen()),
    );
  }

  void _share(String handle) {
    Clipboard.setData(ClipboardData(text: '@$handle'));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('تم نسخ اليوزر')));
  }

  void _openMenu() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _SettingTile(
                icon: Icons.notifications_none_rounded,
                title: 'الإشعارات',
                onTap: () {
                  Navigator.pop(sheetContext);
                  showSoon(context, 'إعدادات الإشعارات');
                },
              ),
              _SettingTile(
                icon: Icons.lock_outline_rounded,
                title: 'الخصوصية والأمان',
                onTap: () {
                  Navigator.pop(sheetContext);
                  showSoon(context, 'الخصوصية');
                },
              ),
              _SettingTile(
                icon: Icons.help_outline_rounded,
                title: 'المساعدة والدعم',
                onTap: () {
                  Navigator.pop(sheetContext);
                  showSoon(context, 'المساعدة');
                },
              ),
              ValueListenableBuilder<AppCfg>(
                valueListenable: AppStudio.config,
                builder: (_, cfg, __) => _SettingTile(
                  icon: Icons.info_outline_rounded,
                  title: 'عن ${cfg.appName}',
                  onTap: () {
                    Navigator.pop(sheetContext);
                    showAboutDialog(
                      context: context,
                      applicationName: '${cfg.appName} – ${cfg.appNameEn}',
                      applicationVersion: AppConstants.version,
                    );
                  },
                ),
              ),
              if (SupabaseConfig.isConfigured)
                _SettingTile(
                  icon: Icons.logout_rounded,
                  title: 'تسجيل الخروج',
                  onTap: () async {
                    Navigator.pop(sheetContext);
                    await signOutAndReset(ref);
                    if (mounted) context.go(AppRoutes.welcome);
                  },
                ),
              if (kEnableStudio)
                _SettingTile(
                  icon: Icons.brush_rounded,
                  title: 'استوديو التخصيص',
                  onTap: () {
                    Navigator.pop(sheetContext);
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const StudioEditor()),
                    );
                  },
                ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(currentUserProvider);
    final profile = ref.watch(myProfileProvider).valueOrNull;
    final user = profile?.user ?? me;
    final bg = Theme.of(context).scaffoldBackgroundColor;
    final topPad = MediaQuery.of(context).padding.top;
    final muted = context.muted;

    final birth = profile?.birthDate;
    final joined = profile?.joinedAt;
    final location = profile?.location ?? '';

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _refresh,
        edgeOffset: topPad,
        child: ListView(
          padding: EdgeInsets.zero,
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            // ── الخلفية + الصورة الشخصية ──
            Stack(
              clipBehavior: Clip.none,
              children: [
                SizedBox(
                  height: 120 + topPad,
                  width: double.infinity,
                  child: _Cover(url: profile?.coverUrl),
                ),
                PositionedDirectional(
                  top: topPad + 8,
                  end: 12,
                  child: _RoundIconButton(
                    icon: Icons.more_horiz_rounded,
                    onTap: _openMenu,
                  ),
                ),
                PositionedDirectional(
                  bottom: -42,
                  start: 16,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration:
                        BoxDecoration(shape: BoxShape.circle, color: bg),
                    child: UserAvatar(user: user, radius: 40),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 50),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    user.name,
                    style: context.textStyles.headlineSmall
                        ?.copyWith(fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '@${user.handle}',
                    textDirection: TextDirection.ltr,
                    style: TextStyle(color: muted, fontSize: 16),
                  ),
                  if (user.bio.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Text(
                      user.bio,
                      style:
                          context.textStyles.bodyLarge?.copyWith(height: 1.55),
                    ),
                  ],
                  if (location.isNotEmpty || birth != null) ...[
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 18,
                      runSpacing: 6,
                      children: [
                        if (location.isNotEmpty)
                          _Info(Icons.location_on_outlined, location),
                        if (birth != null)
                          _Info(Icons.cake_outlined,
                              'مولود في ${_months[birth.month - 1]} ${birth.day}، ${birth.year}'),
                      ],
                    ),
                  ],
                  if (joined != null) ...[
                    const SizedBox(height: 8),
                    _Info(Icons.calendar_month_outlined,
                        'انضم في ${_months[joined.month - 1]} ${joined.year}'),
                  ],
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      _Count(profile?.following ?? 0, 'متابَعة'),
                      const SizedBox(width: 18),
                      _Count(profile?.followers ?? 0, 'متابع'),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: _PillButton(
                          label: 'مشاركة',
                          onTap: () => _share(user.handle),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _PillButton(
                          label: 'تعديل الملف الشخصي',
                          onTap: _edit,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            _TabsBar(
              index: _tab,
              onChanged: (i) => setState(() => _tab = i),
            ),
            ..._content(),
            const SizedBox(height: 96),
          ],
        ),
      ),
    );
  }

  List<Widget> _content() {
    if (_tab == 1) return [const _Empty('لا توجد ردود بعد')];
    if (_tab == 2) return [const _Empty('لا توجد إعادة نشر بعد')];

    final posts = ref.watch(myPostsProvider);
    return posts.when(
      loading: () => const [
        Padding(
          padding: EdgeInsets.all(40),
          child: Center(child: CircularProgressIndicator()),
        ),
      ],
      error: (_, __) => [
        Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            children: [
              const Text('تعذّر تحميل المنشورات'),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => ref.invalidate(myPostsProvider),
                child: const Text('إعادة المحاولة'),
              ),
            ],
          ),
        ),
      ],
      data: (list) {
        final shown =
            _tab == 3 ? list.where((p) => p.imageUrl != null).toList() : list;
        if (shown.isEmpty) {
          return [
            _Empty(_tab == 3 ? 'لا توجد وسائط بعد' : 'لم تنشر شيئاً بعد'),
          ];
        }
        return [
          for (final p in shown)
            PostCard(
              key: ValueKey(p.id),
              post: p,
              onLike: () => ref.read(myPostsProvider.notifier).toggleLike(p.id),
            ),
        ];
      },
    );
  }
}

class _Cover extends StatelessWidget {
  const _Cover({this.url});

  final String? url;

  @override
  Widget build(BuildContext context) {
    const fallback = DecoratedBox(
      decoration: BoxDecoration(gradient: AppColors.brand),
    );
    final u = url;
    if (u == null || u.isEmpty) return fallback;
    return Image.network(
      u,
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) => fallback,
      loadingBuilder: (_, child, progress) => progress == null ? child : fallback,
    );
  }
}

class _RoundIconButton extends StatelessWidget {
  const _RoundIconButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.black.withOpacity(0.45),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 42,
            height: 42,
            child: Icon(icon, color: Colors.white),
          ),
        ),
      );
}

class _Info extends StatelessWidget {
  const _Info(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: context.muted),
          const SizedBox(width: 5),
          Flexible(
            child: Text(text,
                style: TextStyle(color: context.muted, fontSize: 15)),
          ),
        ],
      );
}

class _Count extends StatelessWidget {
  const _Count(this.value, this.label);

  final int value;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            toArabicDigits(value),
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
          ),
          const SizedBox(width: 4),
          Text(label, style: TextStyle(color: context.muted, fontSize: 16)),
        ],
      );
}

class _PillButton extends StatelessWidget {
  const _PillButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(48),
          shape: const StadiumBorder(),
          foregroundColor: context.colors.onSurface,
          side: BorderSide(color: context.hairline, width: 1.5),
          textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
        ),
        child: Text(label),
      );
}

class _TabsBar extends StatelessWidget {
  const _TabsBar({required this.index, required this.onChanged});

  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget tab(int i, Widget child, {int flex = 1}) {
      final selected = i == index;
      return Expanded(
        flex: flex,
        child: InkWell(
          onTap: () => onChanged(i),
          child: Container(
            height: 52,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: selected ? context.colors.onSurface : Colors.transparent,
                  width: 3,
                ),
              ),
            ),
            child: IconTheme(
              data: IconThemeData(
                color: selected ? context.colors.onSurface : context.muted,
                size: 26,
              ),
              child: child,
            ),
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: context.hairline),
          bottom: BorderSide(color: context.hairline),
        ),
      ),
      child: Row(
        children: [
          tab(
            0,
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.article_outlined),
                const SizedBox(width: 8),
                Text(
                  'المنشورات',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color:
                        index == 0 ? context.colors.onSurface : context.muted,
                  ),
                ),
                const Icon(Icons.expand_more_rounded, size: 22),
              ],
            ),
            flex: 2,
          ),
          tab(1, const Icon(Icons.mode_comment_outlined)),
          tab(2, const Icon(Icons.repeat_rounded)),
          tab(3, const Icon(Icons.video_library_outlined)),
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 56),
        child: Center(
          child: Text(text, style: TextStyle(color: context.muted)),
        ),
      );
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
  Widget build(BuildContext context) => ListTile(
        leading: Icon(icon, color: context.colors.primary),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        onTap: onTap,
      );
}
