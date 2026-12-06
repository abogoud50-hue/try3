import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/theme_x.dart';
import '../../../core/widgets/post_content.dart' show showImageViewer;
import '../../../core/widgets/user_avatar.dart';
import '../../../data/models/app_user.dart';
import '../../../data/models/post.dart';
import '../../../data/models/profile_data.dart';
import '../../../data/providers.dart';
import '../../home/presentation/widgets/post_card.dart';
import '../../home/presentation/widgets/story_viewer.dart';
import '../../../data/models/story.dart';
import '../../messages/presentation/chat_screen.dart';
import 'edit_profile_screen.dart';
import 'profile_widgets.dart';
import '../../../core/icons/app_icons.dart';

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

  String _friendState = 'none';
  bool _following = false;
  int _followers = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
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

  void _like(Post post) {
    final list = _posts;
    if (list == null) return;
    var nowLiked = false;
    setState(() {
      _posts = [
        for (final p in list)
          if (p.id == post.id)
            () {
              nowLiked = !p.isLiked;
              return p.copyWith(
                isLiked: nowLiked,
                likes: p.isLiked ? p.likes - 1 : p.likes + 1,
              );
            }()
          else
            p,
      ];
    });
    ref
        .read(socialRepositoryProvider)
        .setLike(post.id, nowLiked)
        .catchError((_) {});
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
    final user = p?.user ?? widget.preview;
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
      body: RefreshIndicator(
        onRefresh: _load,
        edgeOffset: topPad,
        child: ListView(
          padding: EdgeInsets.zero,
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            SizedBox(
              width: double.infinity,
              height: topPad + 10 + 130,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    top: topPad + 10,
                    left: 12,
                    right: 12,
                    height: 130,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(22),
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          final c = p?.coverUrl;
                          if (c != null && c.isNotEmpty) {
                            showImageViewer(context, c);
                          }
                        },
                        child: ProfileCover(url: p?.coverUrl),
                      ),
                    ),
                  ),
                  PositionedDirectional(
                    top: topPad + 20,
                    start: 22,
                    child: ProfileRoundButton(
                      icon: Icons.arrow_forward_rounded,
                      onTap: () => Navigator.pop(context),
                    ),
                  ),
                  Positioned(
                    bottom: -52,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: ProfileAvatar(
                        user: user,
                        hasStory: hasStory,
                        seen: seen,
                        radius: 44,
                        onTap: hasStory
                            ? () => openStories(context, ref, groups, gi)
                            : null,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 60),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(
                        child: Text(
                          user.name,
                          textAlign: TextAlign.center,
                          style: context.textStyles.headlineSmall
                              ?.copyWith(fontWeight: FontWeight.w900),
                        ),
                      ),
                      if (p?.isPrivate ?? false) ...[
                        const SizedBox(width: 6),
                        AppIcon(Icons.lock_rounded,
                            size: 18, color: context.muted),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '@${user.handle}',
                    textDirection: TextDirection.ltr,
                    style: TextStyle(color: context.muted, fontSize: 16),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      ProfileCount(p?.following ?? 0, 'متابَعة'),
                      const SizedBox(width: 18),
                      ProfileCount(_followers, 'متابع'),
                      const SizedBox(width: 18),
                      ProfileCount(p?.friendsCount ?? 0, 'صديق'),
                    ],
                  ),
                ],
              ),
            ),
            ProfileInfoCard(
              bio: bio,
              chips: [
                if (location.isNotEmpty)
                  ProfileChip(Icons.location_on_outlined, location),
                if (birth != null)
                  ProfileChip(
                    Icons.cake_outlined,
                    '${birth.day} ${kProfileMonths[birth.month - 1]}',
                    detail:
                        'مولود في ${birth.day} ${kProfileMonths[birth.month - 1]} ${birth.year}',
                  ),
                if (joined != null)
                  ProfileChip(
                    Icons.calendar_month_outlined,
                    '${joined.day} ${kProfileMonths[joined.month - 1]}',
                    detail:
                        'انضم في ${joined.day} ${kProfileMonths[joined.month - 1]} ${joined.year}',
                  ),
              ],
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
                        Expanded(
                          child: ProfilePillButton(
                            label: 'تعديل الملف الشخصي',
                            onTap: _edit,
                          ),
                        ),
                      ],
                    )
                  else
                    Row(
                      children: [
                        Expanded(flex: 3, child: _friendActions()),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 2,
                          child: ProfilePillButton(
                            label: _following ? 'تتابعه' : 'متابعة',
                            onTap: _toggleFollow,
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton.outlined(
                          onPressed: () => Navigator.of(context, rootNavigator: true).push(
                            MaterialPageRoute(
                                builder: (_) => ChatScreen(user: user)),
                          ),
                          icon: const AppIcon(Icons.mail_outline_rounded),
                        ),
                      ],
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (p != null && locked)
              _LockedCard(name: user.name, state: _friendState)
            else ...[
              ProfileTabsBar(
                index: _tab,
                onChanged: (i) => setState(() => _tab = i),
              ),
              ..._content(),
            ],
            const SizedBox(height: 96),
          ],
        ),
      ),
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

  List<Widget> _content() {
    final posts = _posts;
    if (posts == null) {
      return const [
        Padding(
          padding: EdgeInsets.all(40),
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }
    if (_tab == 1) {
      final urls = [
        for (final x in posts)
          if (x.imageUrl != null) x.imageUrl!
      ];
      if (urls.isEmpty) return [const ProfileEmpty('لا توجد صور بعد')];
      return [ProfileImagesGrid(urls: urls)];
    }
    if (posts.isEmpty) return [const ProfileEmpty('لا توجد منشورات بعد')];
    return [
      for (final post in posts)
        PostCard(key: ValueKey(post.id), post: post, onLike: () => _like(post)),
    ];
  }
}

class _FilledPill extends StatelessWidget {
  const _FilledPill({required this.label, required this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => FilledButton(
        onPressed: onTap,
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(48),
          shape: const StadiumBorder(),
          textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
        ),
        child: Text(label),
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
        borderRadius: BorderRadius.circular(20),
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
