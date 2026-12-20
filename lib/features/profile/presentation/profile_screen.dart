import '../../../core/config/features.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase;
import '../../../data/supabase/account_store.dart';
import '../../../core/widgets/platform_drawer.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../app_studio.dart';
import '../../../core/services/owner_service.dart';
import '../../owner/owner_screen.dart';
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
import '../../../data/models/app_user.dart';
import '../../../data/models/profile_data.dart';
import '../../../data/providers.dart';
import '../../../data/supabase/auth_actions.dart';
import '../../home/presentation/widgets/story_viewer.dart';
import '../../../data/models/story.dart';
import '../application/my_posts_notifier.dart';
import 'connections_screen.dart';
import 'edit_profile_screen.dart';
import 'friend_requests_screen.dart';
import 'privacy_screen.dart';
import 'profile_widgets.dart';
import 'profile_tab_content.dart';
import 'profile_focus_menu.dart';
import '../../home/presentation/widgets/comment_options_menu.dart' show OptionItem;
import '../../../core/icons/app_icons.dart';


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

  Future<void> _openConnections(ConnectionKind kind) async {
    final me = ref.read(currentUserProvider);
    final changed = await openConnections(
      context,
      userId: me.id,
      name: me.name,
      kind: kind,
    );
    if (changed && mounted) ref.invalidate(myProfileProvider);
  }

  int _tab = 0;

  Future<void> _refresh() async {
    ref.invalidate(myProfileProvider);
    ref.invalidate(myPostsProvider);
    ref.invalidate(userCommunitiesProvider);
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

  Future<bool> _confirmDelete(String title) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: const Text('هل أنت متأكد من الحذف؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: ctx.colors.error),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    return ok == true && mounted;
  }

  FocusMenu? _menu;

  @override
  void deactivate() {
    _menu?.close();
    super.deactivate();
  }

  void _openMenu0(FocusMenu m) {
    _menu?.close();
    _menu = m;
  }

  // ───── الغلاف ─────

  List<OptionItem> _coverItems(String? url) => [
        if (url == null || url.isEmpty)
          OptionItem(Icons.add_photo_alternate_outlined, 'إضافة غلاف',
              _pickCover)
        else ...[
          OptionItem(Icons.visibility_outlined, 'معاينة',
              () => showImageViewer(context, url)),
          OptionItem(Icons.image_outlined, 'استبدال', _pickCover),
          OptionItem(
            Icons.delete_outline_rounded,
            'حذف',
            () async {
              if (!await _confirmDelete('حذف صورة الغلاف')) return;
              await _saveCover(
                  const ProfileEdit(removeCover: true), 'تم حذف صورة الغلاف');
            },
            danger: true,
          ),
        ],
      ];

  /// الغلاف ضمن التركيز، والشرائح أسفله بجانب الصورة الشخصية من جهة
  /// «البداية» (مقابل أزرار خيارات الملف).
  FocusMenu _coverMenu(Rect cover, double radius, String? url, bool story) {
    final cfg = AppStudio.config.value;
    final half = cfg.dbl('pfAvatarRadius') +
        cfg.dbl('pfAvatarRing') +
        (story ? 3 : 0);
    final items = _coverItems(url);
    return FocusMenu.open(
      context,
      focus: cover,
      radius: radius,
      items: items,
      origin: (w, h) => Offset(
          startSideLeft(context, cover.center.dx, half, w), cover.bottom + 6),
    );
  }

  void _onCoverTap(TapUpDetails d, Rect cover, double radius, String? url,
      bool story) {
    if (_coverBusy) return;
    if (url == null || url.isEmpty) {
      _openMenu0(_coverMenu(cover, radius, url, story));
    } else {
      showImageViewer(context, url);
    }
  }

  void _onCoverLongPress(Rect cover, double radius, String? url, bool story) {
    if (_coverBusy) return;
    _openMenu0(_coverMenu(cover, radius, url, story));
  }

  // ───── الصورة الشخصية ─────

  bool _avatarBusy = false;

  Future<void> _saveAvatar(ProfileEdit edit, String okMsg) async {
    setState(() => _avatarBusy = true);
    try {
      await ref.read(profileRepositoryProvider).update(edit);
      ref.invalidate(userRepositoryProvider);
      ref.invalidate(myProfileProvider);
      await ref.read(myProfileProvider.future);
      _toast(okMsg);
    } catch (_) {
      _toast('تعذّر تحديث الصورة');
    } finally {
      if (mounted) setState(() => _avatarBusy = false);
    }
  }

  Future<void> _pickAvatar() async {
    try {
      final x = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 900,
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
      await _saveAvatar(ProfileEdit(avatarBytes: bytes, avatarMime: mime),
          'تم تحديث الصورة');
    } catch (_) {
      _toast('تعذّر اختيار الصورة');
    }
  }

  FocusMenu _avatarMenu(Rect avatar, List<OptionItem> items) {
    return FocusMenu.open(
      context,
      focus: avatar,
      radius: avatar.shortestSide / 2,
      items: items,
      origin: (w, h) => avatarMenuOrigin(context, avatar, w, h),
    );
  }

  /// ضغطة: مع قصة ← «معاينة الصورة» و«معاينة القصة»؛ بلا قصة ← تفتح الصورة
  /// (وإن لم توجد صورة فخيار الإضافة).
  void _onAvatarTap(Rect avatar, AppUser user, List<StoryGroup> groups, int gi) {
    if (_avatarBusy) return;
    final photo = user.avatarUrl;
    final has = photo != null && photo.isNotEmpty;
    final story = gi >= 0;
    if (!story && has) {
      showImageViewer(context, photo);
      return;
    }
    _openMenu0(_avatarMenu(avatar, [
      if (has)
        OptionItem(Icons.visibility_outlined, 'معاينة الصورة',
            () => showImageViewer(context, photo)),
      if (story)
        OptionItem(Icons.play_circle_outline_rounded, 'معاينة القصة',
            () => openStories(context, ref, groups, gi)),
      if (!has)
        OptionItem(Icons.add_a_photo_outlined, 'إضافة صورة', _pickAvatar),
    ]));
  }

  /// ضغط مطوّل: معاينة واستبدال وحذف، أو «إضافة صورة» فقط إن لم توجد صورة.
  void _onAvatarLongPress(Rect avatar, AppUser user) {
    if (_avatarBusy) return;
    final photo = user.avatarUrl;
    final has = photo != null && photo.isNotEmpty;
    _openMenu0(_avatarMenu(avatar, [
      if (has) ...[
        OptionItem(Icons.visibility_outlined, 'معاينة',
            () => showImageViewer(context, photo)),
        OptionItem(Icons.image_outlined, 'استبدال', _pickAvatar),
        OptionItem(
          Icons.delete_outline_rounded,
          'حذف',
          () async {
            if (!await _confirmDelete('حذف الصورة الشخصية')) return;
            await _saveAvatar(
                const ProfileEdit(removeAvatar: true), 'تم حذف الصورة');
          },
          danger: true,
        ),
      ] else
        OptionItem(Icons.add_a_photo_outlined, 'إضافة صورة', _pickAvatar),
    ]));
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
                    await AccountStore.remove(
                        Supabase.instance.client.auth.currentUser?.id);
                    await signOutAndReset(ref);
                    if (mounted) context.go(AppRoutes.welcome);
                  },
                ),
              FutureBuilder<bool>(
                future: checkOwner(),
                builder: (_, snap) => snap.data != true
                    ? const SizedBox.shrink()
                    : _SettingTile(
                        icon: Icons.admin_panel_settings_outlined,
                        title: 'لوحة المالك',
                        onTap: () {
                          Navigator.pop(sheetContext);
                          Navigator.of(context, rootNavigator: true).push(
                            MaterialPageRoute(
                                builder: (_) => const OwnerScreen()),
                          );
                        },
                      ),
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
      body: ProfileFocusScope(child: RefreshIndicator(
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
                  onAvatarDoubleTap: () {
                    final u = user.avatarUrl;
                    if (u != null && u.isNotEmpty && !_avatarBusy) {
                      showImageViewer(context, u);
                    }
                  },
                  onAvatarMenuOpen: (r) => _onAvatarLongPress(r, user),
                  onAvatarMenuMove: (p) => _menu?.move(p),
                  onAvatarMenuEnd: () => _menu?.release(),
                  onAvatarRectTap: (r) => _onAvatarTap(r, user, groups, gi),
                  onCoverTapUp: (d, r, rad) =>
                      _onCoverTap(d, r, rad, profile?.coverUrl, hasStory),
                  onCoverLongPress: (d, r, rad) =>
                      _onCoverLongPress(r, rad, profile?.coverUrl, hasStory),
                  onCoverLongPressMove: (p) => _menu?.move(p),
                  onCoverLongPressEnd: () => _menu?.release(),
                  startButtons: [
                    ProfileRoundButton(
                      icon: Icons.menu_rounded,
                      size: bs * 0.72,
                      iconSize: cfg.dbl('pfBtnIconSize') * 0.77,
                      onTap: () => openAppDrawer(context),
                    ),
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
              onTapFollowing: () => _openConnections(ConnectionKind.following),
              onTapFollowers: () => _openConnections(ConnectionKind.followers),
              onTapFriends: () => _openConnections(ConnectionKind.friends),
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
              children: _content(user.id),
            ),
            const SizedBox(height: 96),
          ],
        ),
      )),
    );
  }

  List<Widget> _content(String userId) {
    final tab = profileTabs()[effectiveProfileTab(_tab)];
    final posts = ref.watch(myPostsProvider);
    return [
      ProfileTabContent(
        tab: tab,
        userId: userId,
        posts: posts.valueOrNull,
        postsFailed: posts.hasError,
        onRetryPosts: () => ref.invalidate(myPostsProvider),
        emptyPosts: 'لم تنشر شيئاً بعد',
        onOpenTab: (t) =>
            setState(() => _tab = profileTabs().indexOf(t)),
        onReact: (p, r, l) =>
            ref.read(myPostsProvider.notifier).react(p.id, r, l),
      ),
    ];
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
