import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/features.dart';
import '../../../core/icons/app_icons.dart';
import '../../../core/theme/theme_x.dart';
import '../../../core/widgets/drop.dart';
import '../../../core/widgets/elastic.dart';
import '../../../core/widgets/open_profile.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../data/models/app_user.dart';
import '../../../data/providers.dart';
import '../../home/application/feed_notifier.dart';

/// أنواع القوائم بالترتيب نفسه المعروض في أعداد الملف.
enum ConnectionKind {
  following('following', 'متابَعة', 'لا يتابع أحداً بعد'),
  followers('followers', 'متابِعون', 'لا يوجد متابِعون بعد'),
  friends('friends', 'أصدقاء', 'لا يوجد أصدقاء بعد');

  const ConnectionKind(this.key, this.label, this.empty);
  final String key, label, empty;
}

/// يفتح قائمة المتابَعين/المتابِعين/الأصدقاء. يعيد true إن تغيّر شيء
/// (ليحدّث الملف الأعداد).
Future<bool> openConnections(
  BuildContext context, {
  required String userId,
  required String name,
  required ConnectionKind kind,
}) async {
  final changed = await Navigator.of(context, rootNavigator: true).push<bool>(
    MaterialPageRoute(
      builder: (_) =>
          ConnectionsScreen(userId: userId, name: name, initial: kind),
    ),
  );
  return changed == true;
}

class ConnectionsScreen extends ConsumerStatefulWidget {
  const ConnectionsScreen({
    super.key,
    required this.userId,
    required this.name,
    this.initial = ConnectionKind.followers,
  });

  final String userId;
  final String name;
  final ConnectionKind initial;

  @override
  ConsumerState<ConnectionsScreen> createState() => _ConnectionsScreenState();
}

class _ConnectionsScreenState extends ConsumerState<ConnectionsScreen> {
  late ConnectionKind _kind = widget.initial;
  final _lists = <ConnectionKind, List<AppUser>>{};
  final _failed = <ConnectionKind>{};
  final _busyIds = <String>{};
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    _load(_kind);
  }

  bool get _isSelf => widget.userId == ref.read(currentUserProvider).id;

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _load(ConnectionKind kind) async {
    setState(() => _failed.remove(kind));
    try {
      final list = await ref
          .read(profileRepositoryProvider)
          .connectionsOf(widget.userId, kind.key);
      if (mounted) setState(() => _lists[kind] = list);
    } catch (_) {
      if (mounted) setState(() => _failed.add(kind));
    }
    // أعرف من أتابعهم لعرض زر المتابعة بحالته الصحيحة.
    ref.invalidate(followingIdsProvider);
  }

  void _removeLocal(ConnectionKind kind, String id) {
    setState(() {
      _lists[kind] = [
        for (final u in _lists[kind] ?? const <AppUser>[])
          if (u.id != id) u,
      ];
      _changed = true;
    });
  }

  Future<bool> _confirm(String title, String body, String action) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(action)),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _guard(String id, Future<void> Function() job) async {
    if (_busyIds.contains(id)) return;
    setState(() => _busyIds.add(id));
    try {
      await job();
    } catch (_) {
      _toast('تعذّر تنفيذ العملية، حاول مرة أخرى');
    } finally {
      if (mounted) setState(() => _busyIds.remove(id));
    }
  }

  Future<void> _setFollow(AppUser u, bool follow) => _guard(u.id, () async {
        await ref.read(socialRepositoryProvider).setFollow(u.id, follow);
        ref.invalidate(followingIdsProvider);
        ref.invalidate(storiesProvider);
        ref.invalidate(feedProvider);
        _changed = true;
        // في قائمة «متابَعة» الخاصة بي يختفي من أُلغيت متابعته.
        if (!follow && _isSelf && _kind == ConnectionKind.following) {
          _removeLocal(ConnectionKind.following, u.id);
        } else if (mounted) {
          setState(() {});
        }
      });

  Future<void> _unfollowConfirm(AppUser u) async {
    if (!await _confirm('إلغاء متابعة ${u.name}؟',
        'لن تظهر لك منشوراته وقصصه في الرئيسية.', 'إلغاء المتابعة')) {
      return;
    }
    await _setFollow(u, false);
  }

  Future<void> _removeFollower(AppUser u) async {
    if (!await _confirm(
        'حذف ${u.name} من متابِعيك؟',
        'سيتوقف عن متابعتك دون أن يُبلَّغ، وتُلغى الصداقة بينكما إن وُجدت.',
        'حذف')) {
      return;
    }
    await _guard(u.id, () async {
      await ref.read(profileRepositoryProvider).removeFollower(u.id);
      _removeLocal(ConnectionKind.followers, u.id);
      _lists.remove(ConnectionKind.friends); // قد تتغيّر قائمة الأصدقاء
    });
  }

  Future<void> _unfriend(AppUser u) async {
    if (!await _confirm('إلغاء الصداقة مع ${u.name}؟',
        'ستبقى المتابعة كما هي ما لم تلغِها.', 'إلغاء الصداقة')) {
      return;
    }
    await _guard(u.id, () async {
      await ref.read(profileRepositoryProvider).friendRemove(u.id);
      _removeLocal(ConnectionKind.friends, u.id);
    });
  }

  void _select(int i) {
    final k = ConnectionKind.values[i];
    setState(() => _kind = k);
    if (!_lists.containsKey(k)) _load(k);
  }

  Widget _trailing(AppUser u, Set<String> following, String meId) {
    if (u.id == meId) return const SizedBox.shrink();
    if (_busyIds.contains(u.id)) {
      return const SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2));
    }
    final isFollowing = following.contains(u.id);
    final danger = Theme.of(context).colorScheme.error;

    // ملفي: إدارة كاملة حسب نوع القائمة.
    if (_isSelf) {
      switch (_kind) {
        case ConnectionKind.following:
          return OutlinedButton(
            onPressed: () => _unfollowConfirm(u),
            style: OutlinedButton.styleFrom(
              shape: const StadiumBorder(),
              visualDensity: VisualDensity.compact,
            ),
            child: const Text('إلغاء المتابعة'),
          );
        case ConnectionKind.followers:
          return Row(mainAxisSize: MainAxisSize.min, children: [
            if (!isFollowing)
              DropFollowButton(
                following: false,
                width: 84,
                height: 34,
                onTap: () => _setFollow(u, true),
              ),
            PopupMenuButton<String>(
              icon: const AppIcon(Icons.more_vert_rounded),
              onSelected: (v) {
                if (v == 'remove') _removeFollower(u);
                if (v == 'unfollow') _unfollowConfirm(u);
              },
              itemBuilder: (_) => [
                if (isFollowing)
                  const PopupMenuItem(
                      value: 'unfollow', child: Text('إلغاء المتابعة')),
                PopupMenuItem(
                    value: 'remove',
                    child:
                        Text('حذف المتابِع', style: TextStyle(color: danger))),
              ],
            ),
          ]);
        case ConnectionKind.friends:
          return Row(mainAxisSize: MainAxisSize.min, children: [
            PopupMenuButton<String>(
              icon: const AppIcon(Icons.more_vert_rounded),
              onSelected: (v) {
                if (v == 'unfriend') _unfriend(u);
                if (v == 'unfollow') _unfollowConfirm(u);
              },
              itemBuilder: (_) => [
                if (isFollowing)
                  const PopupMenuItem(
                      value: 'unfollow', child: Text('إلغاء المتابعة')),
                PopupMenuItem(
                    value: 'unfriend',
                    child: Text('إلغاء الصداقة',
                        style: TextStyle(color: danger))),
              ],
            ),
          ]);
      }
    }

    // ملف شخص آخر: متابعة / إلغاء متابعة لكل صف.
    return DropFollowButton(
      following: isFollowing,
      width: 92,
      height: 34,
      onTap: () => isFollowing ? _unfollowConfirm(u) : _setFollow(u, true),
    );
  }

  @override
  Widget build(BuildContext context) {
    final following =
        ref.watch(followingIdsProvider).valueOrNull ?? const <String>{};
    final meId = ref.watch(currentUserProvider).id;
    final list = _lists[_kind];
    final failed = _failed.contains(_kind);

    Widget body;
    if (failed) {
      body = Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('تعذّر تحميل القائمة', style: TextStyle(color: context.muted)),
          TextButton(
              onPressed: () => _load(_kind),
              child: const Text('إعادة المحاولة')),
        ]),
      );
    } else if (list == null) {
      body = const Center(child: CircularProgressIndicator());
    } else if (list.isEmpty) {
      body = ListView(children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 64),
          child: Text(
            _isSelf
                ? switch (_kind) {
                    ConnectionKind.following => 'لا تتابع أحداً بعد',
                    ConnectionKind.followers => 'لا يوجد متابِعون بعد',
                    ConnectionKind.friends => 'لا يوجد أصدقاء بعد',
                  }
                : _kind.empty,
            textAlign: TextAlign.center,
            style: context.textStyles.bodyLarge?.copyWith(color: context.muted),
          ),
        ),
      ]);
    } else {
      body = ListView.builder(
        padding: const EdgeInsets.only(bottom: 32),
        itemCount: list.length,
        itemBuilder: (_, i) {
          final u = list[i];
          return ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16),
            leading: UserAvatar(user: u),
            title: Text(u.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w800)),
            subtitle: !kShowHandle
                ? null
                : Text('@${u.handle}', textDirection: TextDirection.ltr),
            trailing: _trailing(u, following, meId),
            onTap: () => openUserProfile(context, u),
          );
        },
      );
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_changed);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_isSelf ? 'اتصالاتي' : widget.name),
          leading: BackButton(
              onPressed: () => Navigator.of(context).pop(_changed)),
        ),
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: ElasticTabsBar(
              index: _kind.index,
              height: 40,
              fontSize: 14,
              onChanged: _select,
              labels: [for (final k in ConnectionKind.values) Text(k.label)],
            ),
          ),
          Expanded(
            child: RefreshIndicator(onRefresh: () => _load(_kind), child: body),
          ),
        ]),
      ),
    );
  }
}
