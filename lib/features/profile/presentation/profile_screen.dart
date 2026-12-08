import '../../../core/config/features.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../app_studio.dart';
import '../../../core/config/supabase_config.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/theme_controller.dart';
import '../../../core/theme/theme_x.dart';
import '../../../core/utils/arabic_numbers.dart';
import '../../../core/utils/tab_refresh.dart';
import '../../../core/utils/ui.dart';
import '../../../core/widgets/post_content.dart' show showImageViewer;
import '../../../core/widgets/user_avatar.dart';
import '../../../data/models/profile_data.dart';
import '../../../data/providers.dart';
import '../../../data/supabase/auth_actions.dart';
import '../../home/presentation/widgets/post_card.dart';
import '../../home/presentation/widgets/story_viewer.dart';
import '../../../data/models/story.dart';
import '../application/my_posts_notifier.dart';
import 'edit_profile_screen.dart';
import 'friend_requests_screen.dart';
import 'privacy_screen.dart';
import 'profile_widgets.dart';
import '../../../core/icons/app_icons.dart';
import '../../../core/widgets/motion.dart';


class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final _refreshKey = GlobalKey<RefreshIndicatorState>();
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    profileReselect.addListener(_onReselect);
  }

  @override
  void dispose() {
    profileReselect.removeListener(_onReselect);
    _scroll.dispose();
    super.dispose();
  }

  void _onReselect() => _refreshKey.currentState?.show();

  int _tab = 0;

  Future<void> _refresh() async {
    ref.invalidate(myProfileProvider);
    ref.invalidate(myPostsProvider);
    try {
      await ref.read(myProfileProvider.future);
    } catch (_) {}
  }

  Future<void> _edit() async {
    await Navigator.of(context, rootNavigator: true).push<bool>(
      MaterialPageRoute(builder: (_) => const EditProfileScreen()),
    );
  }

  bool _coverBusy = false;
  static const int _maxCoverBytes = 5 * 1024 * 1024;

  void _toast(String msg) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg)));

  Future<void> _saveCover(ProfileEdit edit, String okMsg) async {
    setState(() => _coverBusy = true);
    try {
      await ref.read(profileRepositoryProvider).update(edit);
      ref.invalidate(userRepositoryProvider);
      ref.invalidate(myProfileProvider);
      await ref.read(myProfileProvider.future);
      _toast(okMsg);
    } catch (_) {
      _toast('تعذّر تحديث الغلاف');
    } finally {
      if (mounted) setState(() => _coverBusy = false);
    }
  }

  Future<void> _pickCover() async {
    try {
      final x = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1800,
        imageQuality: 85,
      );
      if (x == null) return;
      final bytes = await x.readAsBytes();
      if (bytes.length > _maxCoverBytes) {
        _toast('الصورة كبيرة (الحد الأقصى ٥ ميجا)');
        return;
      }
      final mime = x.mimeType ??
          (x.path.toLowerCase().endsWith('.png') ? 'image/png' : 'image/jpeg');
      await _saveCover(
          ProfileEdit(coverBytes: bytes, coverMime: mime), 'تم تحديث الغلاف');
    } catch (_) {
      _toast('تعذّر اختيار الصورة');
    }
  }

  void _onCoverTap(TapUpDetails d, String? url) {
    if (_coverBusy) return;
    if (url == null || url.isEmpty) {
      // لا غلاف: الضغط على الكتابة أو الغلاف كله يفتح «تحميل صورة غلاف»
      showCoverMenu(context, center: d.globalPosition, items: [
        CoverMenuItem(
            Icons.add_photo_alternate_outlined, 'تحميل صورة غلاف', _pickCover),
      ]);
    } else {
      showImageViewer(context, url);
    }
  }

  void _onCoverLongPress(LongPressStartDetails d, String? url) {
    if (_coverBusy || url == null || url.isEmpty) return;
    showCoverMenu(context, center: d.globalPosition, items: [
      CoverMenuItem(Icons.image_outlined, 'تغيير صورة الغلاف', _pickCover),
      CoverMenuItem(
        Icons.delete_outline_rounded,
        'حذف صورة الغلاف',
        () => _saveCover(
            const ProfileEdit(removeCover: true), 'تم حذف صورة الغلاف'),
      ),
    ]);
  }

  void _share(String handle) {
    Clipboard.setData(ClipboardData(text: '@$handle'));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('تم نسخ اليوزر')));
  }

  void _openMenu() {
    showModalBottomSheet<void>(
      useRootNavigator: true,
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
              ValueListenableBuilder<ThemeMode>(
                valueListenable: ThemeController.mode,
                builder: (_, m, __) => _SettingTile(
                  icon: ThemeController.icon(m),
                  title: 'المظهر: ${ThemeController.label(m)}',
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _pickTheme(context);
                  },
                ),
              ),
              _SettingTile(
                icon: Icons.group_add_outlined,
                title: 'طلبات الصداقة',
                onTap: () {
                  Navigator.pop(sheetContext);
                  Navigator.of(context, rootNavigator: true).push(
                    MaterialPageRoute(
                        builder: (_) => const FriendRequestsScreen()),
                  );
                },
              ),
              _SettingTile(
                icon: Icons.lock_outline_rounded,
                title: 'الخصوصية والأمان',
                onTap: () {
                  Navigator.pop(sheetContext);
                  Navigator.of(context, rootNavigator: true).push(
                    MaterialPageRoute(builder: (_) => const PrivacyScreen()),
                  );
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
                    Navigator.of(context, rootNavigator: true).push(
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

  void _pickTheme(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => ValueListenableBuilder<ThemeMode>(
        valueListenable: ThemeController.mode,
        builder: (_, cur, __) => SimpleDialog(
          title: const Text('المظهر'),
          children: [
            for (final m in ThemeMode.values)
              ListTile(
                leading: AppIcon(ThemeController.icon(m)),
                title: Text(ThemeController.label(m)),
                trailing: cur == m ? const AppIcon(Icons.check_rounded) : null,
                onTap: () {
                  ThemeController.set(m);
                  Navigator.pop(ctx);
                },
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(currentUserProvider);
    final profile = ref.watch(myProfileProvider).valueOrNull;
    final user = profile?.user ?? me;
    final topPad = MediaQuery.of(context).padding.top;
    final birth = profile?.birthDate;
    final joined = profile?.joinedAt;
    final location = profile?.location ?? '';

    final groups =
        ref.watch(storiesProvider).valueOrNull ?? const <StoryGroup>[];
    final gi = groups.indexWhere((g) => g.user.id == user.id);
    final hasStory = gi >= 0;
    final seen = hasStory && groups[gi].allViewed;

    return Scaffold(
      body: RefreshIndicator(
        key: _refreshKey,
        onRefresh: _refresh,
        edgeOffset: topPad,
        child: ListView(
          controller: _scroll,
          padding: EdgeInsets.zero,
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            // ── غلاف بطاقة عائمة + صورة دائرية في المنتصف ──
            StudioBuilder(
              builder: (context, cfg) {
                final bs = cfg.dbl('pfBtnSize');
                return ProfileHeaderStack(
                  scroll: _scroll,
                  user: user,
                  topPad: topPad,
                  coverUrl: profile?.coverUrl,
                  coverBusy: _coverBusy,
                  hasStory: hasStory,
                  seen: seen,
                  onAvatarTap:
                      hasStory ? () => openStories(context, ref, groups, gi) : null,
                  onCoverTapUp: (d) => _onCoverTap(d, profile?.coverUrl),
                  onCoverLongPress: (d) =>
                      _onCoverLongPress(d, profile?.coverUrl),
                  startButtons: [
                    if (kShowHandle && cfg.flag('pfBtnShare'))
                      ProfileRoundButton(
                        icon: Icons.share_outlined,
                        size: bs * 0.72,
                        iconSize: cfg.dbl('pfBtnIconSize') * 0.77,
                        onTap: () => _share(user.handle),
                      ),
                  ],
                  endButtons: [
                    if (cfg.flag('pfBtnEdit'))
                      ProfileRoundButton(
                        icon: Icons.edit_outlined,
                        onTap: _edit,
                      ),
                    // زر «المزيد» يبقى ظاهراً دائماً: منه الإعدادات والاستوديو.
                    ProfileRoundButton(
                      icon: Icons.more_horiz_rounded,
                      onTap: _openMenu,
                    ),
                  ],
                );
              },
            ),
            StudioBuilder(
              builder: (_, cfg) =>
                  SizedBox(height: ProfileHeaderStack.gapBelow(cfg)),
            ),
            ProfileIdentity(
              name: user.name,
              handle: user.handle,
              following: profile?.following ?? 0,
              followers: profile?.followers ?? 0,
              friends: profile?.friendsCount ?? 0,
            ),
            ProfileInfoCard(
              bio: user.bio,
              chips: buildProfileChips(
                location: location,
                birth: birth,
                joined: joined,
              ),
            ),
            StudioBuilder(
              builder: (_, cfg) =>
                  SizedBox(height: cfg.dbl('pfGapAfterHeader')),
            ),
            ProfileTabsBar(
              index: effectiveProfileTab(_tab),
              onChanged: (i) => setState(() => _tab = i),
            ),
            SwipeTabs(
              index: effectiveProfileTab(_tab),
              onChanged: (i) => setState(() => _tab = i),
              children: _content(),
            ),
            const SizedBox(height: 96),
          ],
        ),
      ),
    );
  }

  List<Widget> _content() {
    final posts = ref.watch(myPostsProvider);
    return posts.when(
      loading: () => const [PostSkeletonList(count: 2)],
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
        if (effectiveProfileTab(_tab) == 1) {
          final urls = [
            for (final p in list)
              if (p.imageUrl != null) p.imageUrl!
          ];
          if (urls.isEmpty) return [const ProfileEmpty('لا توجد صور بعد')];
          return [ProfileImagesGrid(urls: urls)];
        }
        if (list.isEmpty) return [const ProfileEmpty('لم تنشر شيئاً بعد')];
        return [
          for (var i = 0; i < list.length; i++)
            PostEntrance(
              key: ValueKey(list[i].id),
              id: list[i].id,
              index: i,
              child: PostCard(
                post: list[i],
                onReact: (r, l) => ref
                    .read(myPostsProvider.notifier)
                    .react(list[i].id, r, l),
              ),
            ),
        ];
      },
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
  Widget build(BuildContext context) => ListTile(
        leading: AppIcon(icon, color: context.colors.primary),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        onTap: onTap,
      );
}
