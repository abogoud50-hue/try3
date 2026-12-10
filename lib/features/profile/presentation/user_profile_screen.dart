import '../../../core/config/features.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app_studio.dart';
import '../../../core/theme/theme_x.dart';
import '../../../core/utils/arabic_numbers.dart';
import '../../../core/widgets/post_content.dart' show showImageViewer;
import '../../../core/widgets/user_avatar.dart';
import '../../../data/models/app_user.dart';
import '../../../data/models/post.dart';
import '../../../data/models/profile_data.dart';
import '../../../data/providers.dart';
import '../../home/application/feed_notifier.dart';
import '../../home/presentation/widgets/story_viewer.dart';
import '../../../data/models/story.dart';
import '../../messages/presentation/chat_screen.dart';
import 'connections_screen.dart';
import 'edit_profile_screen.dart';
import 'profile_widgets.dart';
import 'profile_tab_content.dart';
import '../../home/presentation/widgets/post_options.dart' show pickReportReason;
import '../../../core/icons/app_icons.dart';
import '../../../core/widgets/drop.dart';

/// ملف مستخدم (معاينة) يُفتح من أي اسم أو صورة أو ذكر أو إعجاب.
class UserProfileScreen extends ConsumerStatefulWidget {
  const UserProfileScreen({super.key, required this.userId, this.preview});

  final String userId;

  /// بيانات أولية تظهر فوراً قبل اكتمال التحميل.
  final AppUser? preview;

  @override
  ConsumerState<UserProfileScreen> createState() => _UserProfileScreenState();
}

class _UserProfileScreenState extends ConsumerState<UserProfileScreen> {
  ProfileData? _p;
  List<Post>? _posts;
  bool _failed = false;
  bool _busy = false;
  int _tab = 0;
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  String _friendState = 'none';
  bool _following = false;
  bool _followsMe = false;
  bool _blocked = false;
  int _followers = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    ref.invalidate(userCommunitiesProvider(widget.userId));
    try {
      final repo = ref.read(profileRepositoryProvider);
      final p = await repo.profileOf(widget.userId);
      if (!mounted) return;
      if (p == null) {
        setState(() => _failed = true);
        return;
      }
      setState(() {
        _p = p;
        _failed = false;
        _friendState = p.friendState;
        _following = p.isFollowing;
        _followers = p.followers;
      });
      if (widget.userId != ref.read(currentUserProvider).id) {
        try {
          final fm = await repo.followsMe(widget.userId);
          final bl = await repo.isBlocked(widget.userId);
          if (mounted) setState(() {
            _followsMe = fm;
            _blocked = bl;
          });
        } catch (_) {}
      }
      if (!p.locked) {
        final posts = await repo.postsOf(widget.userId);
        if (mounted) setState(() => _posts = posts);
      } else {
        setState(() => _posts = const []);
      }
    } catch (_) {
      if (mounted && _p == null) setState(() => _failed = true);
    }
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _run(Future<String> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final state = await action();
      if (!mounted) return;
      setState(() => _friendState = state);
      // قد يتغيّر ما يظهر لي (حساب خاص) بعد القبول/الإلغاء
      await _load();
    } catch (_) {
      _toast('تعذّر تنفيذ العملية، حاول مرة أخرى');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggleFollow() async {
    if (_busy) return;
    final next = !_following;
    setState(() {
      _busy = true;
      _following = next;
      _followers += next ? 1 : -1;
    });
    try {
      await ref.read(socialRepositoryProvider).setFollow(widget.userId, next);
      ref.invalidate(followingIdsProvider);
      ref.invalidate(feedProvider);
    } catch (_) {
      if (mounted) {
        setState(() {
          _following = !next;
          _followers += next ? -1 : 1;
        });
      }
      _toast('تعذّر تنفيذ العملية');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmUnfriend() async {
    final ok = await showModalBottomSheet<bool>(
      useRootNavigator: true,
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const AppIcon(Icons.person_remove_alt_1_outlined),
              title: const Text('إلغاء الصداقة'),
              onTap: () => Navigator.pop(ctx, true),
            ),
            ListTile(
              leading: const AppIcon(Icons.close_rounded),
              title: const Text('رجوع'),
              onTap: () => Navigator.pop(ctx, false),
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      await _run(() => ref.read(profileRepositoryProvider).friendRemove(widget.userId));
    }
  }

  void _react(Post post, String? r, int level) {
    final list = _posts;
    if (list == null) return;
    setState(() {
      _posts = [
        for (final p in list) if (p.id == post.id) p.withReaction(r, level) else p,
      ];
    });
    ref
        .read(socialRepositoryProvider)
        .setReaction(post.id, r, level: level)
        .catchError((_) {});
  }

  // ───── خيارات الملف (إبلاغ / حظر / النشاط المشترك) ─────

  void _openOptions(AppUser user) {
    final name = user.firstName.isEmpty ? user.name : user.firstName;
    final danger = Theme.of(context).colorScheme.error;
    showModalBottomSheet<void>(
      useRootNavigator: true,
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const AppIcon(Icons.people_outline_rounded),
              title: const Text('نشاطنا المشترك'),
              onTap: () {
                Navigator.pop(sheet);
                _showShared(name);
              },
            ),
            ListTile(
              leading: const AppIcon(Icons.flag_outlined),
              title: Text('إبلاغ عن $name'),
              onTap: () {
                Navigator.pop(sheet);
                _report(name);
              },
            ),
            ListTile(
              leading: AppIcon(Icons.block_rounded, color: danger),
              title: Text(_blocked ? 'إلغاء حظر $name' : 'حظر $name',
                  style: TextStyle(color: danger)),
              onTap: () {
                Navigator.pop(sheet);
                _blocked ? _unblock(name) : _block(name);
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<void> _showShared(String name) async {
    Map<String, int>? data;
    try {
      data = await ref.read(profileRepositoryProvider).sharedActivity(widget.userId);
    } catch (_) {}
    if (!mounted) return;
    if (data == null || data.isEmpty) {
      _toast('تعذّر تحميل النشاط المشترك. تأكد من تشغيل update23.sql');
      return;
    }
    final d = data;
    String n(String k) => toArabicDigits(d[k] ?? 0);
    final rows = <(IconData, String)>[
      (Icons.swap_horiz_rounded,
          _following && _followsMe ? 'متابعة متبادلة' : _following ? 'أنت تتابع $name' : _followsMe ? '$name يتابعك' : 'لا توجد متابعة'),
      (Icons.group_outlined, 'أصدقاء مشتركون: ${n('mutual_friends')}'),
      (Icons.favorite_border_rounded, 'إعجاباتك بمنشورات $name: ${n('my_likes')}'),
      (Icons.favorite_rounded, 'إعجابات $name بمنشوراتك: ${n('their_likes')}'),
      (Icons.mode_comment_outlined, 'تعليقاتك على منشورات $name: ${n('my_comments')}'),
      (Icons.chat_bubble_outline_rounded, 'تعليقات $name على منشوراتك: ${n('their_comments')}'),
    ];
    await showModalBottomSheet<void>(
      useRootNavigator: true,
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text('نشاطنا المشترك',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            ),
            for (final r in rows)
              ListTile(
                dense: true,
                leading: AppIcon(r.$1),
                title: Text(r.$2),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<void> _report(String name) async {
    final reason = await pickReportReason(context);
    if (reason == null) return;
    try {
      await ref.read(profileRepositoryProvider).reportUser(widget.userId, reason);
      _toast('تم إرسال البلاغ، شكراً لك');
    } catch (_) {
      _toast('تعذّر إرسال البلاغ. تأكد من تشغيل update23.sql');
    }
  }

  Future<void> _block(String name) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('حظر $name؟'),
        content: Text(
            'ستُلغى المتابعة والصداقة بينكما، ولن يظهر لك محتوى $name ولن يظهر لـ$name محتواك ولن تتراسلا.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('حظر')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(profileRepositoryProvider).blockUser(widget.userId);
      ref.invalidate(followingIdsProvider);
      ref.invalidate(conversationsProvider);
      if (!mounted) return;
      _toast('تم حظر $name');
      Navigator.pop(context);
    } catch (_) {
      _toast('تعذّر الحظر. تأكد من تشغيل update23.sql');
    }
  }

  Future<void> _unblock(String name) async {
    try {
      await ref.read(profileRepositoryProvider).unblockUser(widget.userId);
      if (!mounted) return;
      setState(() => _blocked = false);
      _toast('تم إلغاء حظر $name');
      await _load();
    } catch (_) {
      _toast('تعذّر إلغاء الحظر');
    }
  }

  /// قوائم المتابَعة والمتابِعين والأصدقاء. الحساب الخاص المقفل لا يفتحها.
  Future<void> _openConnections(ConnectionKind kind) async {
    if (_p?.locked ?? false) {
      _toast('هذا الحساب خاص. أضِفه كصديق لرؤية قوائمه');
      return;
    }
    final changed = await openConnections(
      context,
      userId: widget.userId,
      name: _p?.user.name ?? widget.preview?.name ?? '',
      kind: kind,
    );
    if (changed && mounted) {
      ref.invalidate(myProfileProvider);
      await _load();
    }
  }

  Future<void> _edit() async {
    await Navigator.of(context, rootNavigator: true).push<bool>(
      MaterialPageRoute(builder: (_) => const EditProfileScreen()),
    );
    ref.invalidate(myProfileProvider);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(currentUserProvider);
    final p = _p;
    // معاينة ملفي من تعليق أو تفاعل أو غيره: نفس بياناتي في قسم «حسابي»
    // (الصورة والغلاف)، لا نسخة قديمة محفوظة داخل التعليق أو الإشعار.
    final selfId = widget.userId == me.id;
    final mine = selfId ? ref.watch(myProfileProvider).valueOrNull : null;
    final user = mine?.user ?? p?.user ?? (selfId ? me : widget.preview);
    final coverUrl = mine?.coverUrl ?? p?.coverUrl;
    final topPad = MediaQuery.of(context).padding.top;

    if (user == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(
          child: _failed
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('تعذّر تحميل الملف الشخصي'),
                    TextButton(
                      onPressed: () {
                        setState(() => _failed = false);
                        _load();
                      },
                      child: const Text('إعادة المحاولة'),
                    ),
                  ],
                )
              : const CircularProgressIndicator(),
        ),
      );
    }

    final isSelf = widget.userId == me.id || _friendState == 'self';
    final bg = Theme.of(context).scaffoldBackgroundColor;
    final locked = p?.locked ?? false;
    final location = p?.location ?? '';
    final joined = p?.joinedAt;
    final bio = p?.user.bio ?? user.bio;

    final groups =
        ref.watch(storiesProvider).valueOrNull ?? const <StoryGroup>[];
    final gi = groups.indexWhere((g) => g.user.id == user.id);
    final hasStory = gi >= 0;
    final seen = hasStory && groups[gi].allViewed;
    final birth = p?.birthDate;

    return Scaffold(
      body: ProfileFocusScope(child: RefreshIndicator(
        onRefresh: _load,
        edgeOffset: topPad,
        child: ListView(
          controller: _scroll,
          padding: EdgeInsets.zero,
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            ProfileHeaderStack(
              scroll: _scroll,
              user: user,
              topPad: topPad,
              coverUrl: coverUrl,
              hasStory: hasStory,
              seen: seen,
              onAvatarTap: hasStory
                  ? () => openStories(context, ref, groups, gi)
                  : (user.avatarUrl?.isNotEmpty ?? false)
                      ? () => showImageViewer(context, user.avatarUrl!)
                      : null,
              onCoverTapUp: (_, __, ___) {
                final c = coverUrl;
                if (c != null && c.isNotEmpty) showImageViewer(context, c);
              },
              startButtons: [
                ProfileRoundButton(
                  icon: Icons.arrow_forward_rounded,
                  onTap: () => Navigator.pop(context),
                ),
              ],
              endButtons: [
                if (!isSelf)
                  ProfileRoundButton(
                    icon: Icons.more_horiz_rounded,
                    onTap: () => _openOptions(user),
                  ),
              ],
            ),
            StudioBuilder(
              builder: (_, cfg) =>
                  SizedBox(height: ProfileHeaderStack.gapBelow(cfg)),
            ),
            ProfileIdentity(
              name: user.name,
              handle: user.handle,
              following: p?.following ?? 0,
              followers: _followers,
              friends: p?.friendsCount ?? 0,
              locked: p?.isPrivate ?? false,
              onTapFollowing: p == null
                  ? null
                  : () => _openConnections(ConnectionKind.following),
              onTapFollowers: p == null
                  ? null
                  : () => _openConnections(ConnectionKind.followers),
              onTapFriends: p == null
                  ? null
                  : () => _openConnections(ConnectionKind.friends),
            ),
            ProfileInfoCard(
              bio: bio,
              chips: buildProfileChips(
                location: location,
                birth: birth,
                joined: joined,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 18),
                  if (p == null)
                    const Center(child: CircularProgressIndicator())
                  else if (isSelf)
                    Row(
                      children: [
                        if (kShowHandle) ...[
                        Expanded(
                          child: ProfilePillButton(
                            label: 'مشاركة',
                            onTap: () {
                              Clipboard.setData(
                                  ClipboardData(text: '@${user.handle}'));
                              _toast('تم نسخ اليوزر');
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        ],
                        Expanded(
                          child: ProfilePillButton(
                            label: 'تعديل الملف الشخصي',
                            onTap: _edit,
                          ),
                        ),
                      ],
                    )
                  else
                    StudioBuilder(
                      builder: (context, cfg) => Row(
                        children: [
                          // الصداقة تشترط متابعة متبادلة (أو علاقة قائمة: طلب/صداقة).
                          if (cfg.flag('pfShowFriendBtn') &&
                              (_friendState != 'none' ||
                                  (_following && _followsMe))) ...[
                            Expanded(flex: 3, child: _friendActions()),
                            const SizedBox(width: 8),
                          ],
                          Expanded(
                            flex: 2,
                            child: LayoutBuilder(
                              builder: (_, box) => DropFollowButton(
                                following: _following,
                                onTap: _toggleFollow,
                                width: box.maxWidth,
                                height: cfg.dbl('pfActionHeight'),
                              ),
                            ),
                          ),
                          if (cfg.flag('pfShowMsgBtn')) ...[
                            const SizedBox(width: 8),
                            IconButton.outlined(
                              onPressed: () =>
                                  Navigator.of(context, rootNavigator: true)
                                      .push(
                                MaterialPageRoute(
                                    builder: (_) => ChatScreen(user: user)),
                              ),
                              icon: const AppIcon(Icons.mail_outline_rounded),
                            ),
                          ],
                        ],
                      ),
                    ),
                ],
              ),
            ),
            StudioBuilder(
              builder: (_, cfg) =>
                  SizedBox(height: cfg.dbl('pfGapAfterHeader')),
            ),
            if (p != null && locked)
              _LockedCard(name: user.name, state: _friendState)
            else ...[
              ProfileTabsBar(
                index: effectiveProfileTab(_tab),
                onChanged: (i) => setState(() => _tab = i),
              ),
              SwipeTabs(
                index: effectiveProfileTab(_tab),
                onChanged: (i) => setState(() => _tab = i),
                children: _content(),
              ),
            ],
            const SizedBox(height: 96),
          ],
        ),
      )),
    );
  }

  Widget _friendActions() {
    final repo = ref.read(profileRepositoryProvider);
    switch (_friendState) {
      case 'pending_out':
        return ProfilePillButton(
          label: 'تم إرسال الطلب',
          onTap: _busy ? () {} : () => _run(() => repo.friendRemove(widget.userId)),
        );
      case 'pending_in':
        return Row(
          children: [
            Expanded(
              child: _FilledPill(
                label: 'قبول',
                onTap: _busy
                    ? null
                    : () => _run(() => repo.friendRespond(widget.userId, true)),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: ProfilePillButton(
                label: 'رفض',
                onTap: _busy
                    ? () {}
                    : () => _run(() => repo.friendRespond(widget.userId, false)),
              ),
            ),
          ],
        );
      case 'friends':
        return ProfilePillButton(
          label: 'أصدقاء ✓',
          onTap: _busy ? () {} : _confirmUnfriend,
        );
      default:
        return _FilledPill(
          label: 'إضافة صديق',
          onTap: _busy ? null : () => _run(() => repo.friendRequest(widget.userId)),
        );
    }
  }

  List<Widget> _content() => [
        ProfileTabContent(
          tab: profileTabs()[effectiveProfileTab(_tab)],
          userId: widget.userId,
          posts: _posts,
          emptyPosts: 'لا توجد منشورات بعد',
          onOpenTab: (t) =>
              setState(() => _tab = profileTabs().indexOf(t)),
          onReact: _react,
        ),
      ];
}

class _FilledPill extends StatelessWidget {
  const _FilledPill({required this.label, required this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => StudioBuilder(
        builder: (context, cfg) => FilledButton(
          onPressed: onTap,
          style: FilledButton.styleFrom(
            minimumSize: Size.fromHeight(cfg.dbl('pfActionHeight')),
            shape: const StadiumBorder(),
            textStyle:
                const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
          ),
          child: Text(label),
        ),
      );
}

class _LockedCard extends StatelessWidget {
  const _LockedCard({required this.name, required this.state});

  final String name;
  final String state;

  @override
  Widget build(BuildContext context) {
    final hint = state == 'pending_out'
        ? 'تم إرسال طلب الصداقة، بانتظار القبول.'
        : state == 'pending_in'
            ? 'أرسل لك $name طلب صداقة، اقبله لرؤية منشوراته.'
            : 'أرسل طلب صداقة لرؤية منشورات $name.';
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 36),
      decoration: BoxDecoration(
        border: Border.all(color: context.hairline),
        borderRadius: BorderRadius.circular(dsL),
      ),
      child: Column(
        children: [
          AppIcon(Icons.lock_outline_rounded, size: 44, color: context.muted),
          const SizedBox(height: 12),
          const Text('هذا الحساب خاص',
              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
          const SizedBox(height: 6),
          Text(hint,
              textAlign: TextAlign.center,
              style: TextStyle(color: context.muted, height: 1.5)),
        ],
      ),
    );
  }
}
