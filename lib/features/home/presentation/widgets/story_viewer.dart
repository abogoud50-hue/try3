import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/icons/app_icons.dart';
import '../../../../core/utils/arabic_numbers.dart';
import '../../../../core/utils/time_ago.dart';
import '../../../../core/widgets/user_avatar.dart';
import '../../../../data/models/story.dart';
import '../../../../data/providers.dart';
import 'story_privacy_sheet.dart';

const _storySeconds = 6;
const _reactionEmojis = ['❤️', '😂', '😮', '😢', '👏', '🔥'];

/// يفتح عارض القصص على مجموعة [index] ضمن [groups]،
/// وينتقل تلقائياً بين المستخدمين بالتتابع.
Future<void> openStories(
  BuildContext context,
  WidgetRef ref,
  List<StoryGroup> groups,
  int index,
) async {
  await Navigator.of(context).push(
    PageRouteBuilder<void>(
      opaque: true,
      transitionDuration: const Duration(milliseconds: 220),
      reverseTransitionDuration: const Duration(milliseconds: 180),
      pageBuilder: (_, __, ___) => StoryViewer(groups: groups, initial: index),
      transitionsBuilder: (_, anim, __, child) =>
          FadeTransition(opacity: anim, child: child),
    ),
  );
  // تحديث حالة المشاهدة (الحلقة الملوّنة/الرمادية)
  ref.invalidate(storiesProvider);
}

class StoryViewer extends ConsumerStatefulWidget {
  const StoryViewer({super.key, required this.groups, this.initial = 0});

  final List<StoryGroup> groups;
  final int initial;

  @override
  ConsumerState<StoryViewer> createState() => _StoryViewerState();
}

class _StoryViewerState extends ConsumerState<StoryViewer> {
  late final PageController _gc;
  late List<StoryGroup> _groups;
  int _g = 0;

  @override
  void initState() {
    super.initState();
    _groups = [...widget.groups];
    _g = widget.initial.clamp(0, math.max(0, _groups.length - 1));
    _gc = PageController(initialPage: _g);
  }

  @override
  void dispose() {
    _gc.dispose();
    super.dispose();
  }

  void _close() {
    if (mounted) Navigator.of(context).pop();
  }

  void _nextGroup() {
    if (_g >= _groups.length - 1) {
      _close();
    } else {
      _gc.nextPage(
        duration: const Duration(milliseconds: 380),
        curve: Curves.easeOutCubic,
      );
    }
  }

  /// يرجع true إذا انتقل فعلاً للمجموعة السابقة.
  bool _prevGroup() {
    if (_g <= 0) return false;
    _gc.previousPage(
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeOutCubic,
    );
    return true;
  }

  void _removeCurrentGroup() {
    if (_groups.length <= 1) {
      _close();
      return;
    }
    final removedLast = _g == _groups.length - 1;
    setState(() {
      _groups.removeAt(_g);
      if (removedLast) _g = _groups.length - 1;
    });
    if (removedLast) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_gc.hasClients) _gc.jumpToPage(_g);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(currentUserProvider);
    return Scaffold(
      backgroundColor: Colors.black,
      body: PageView.builder(
        controller: _gc,
        itemCount: _groups.length,
        onPageChanged: (v) => setState(() => _g = v),
        itemBuilder: (context, i) {
          final group = _groups[i];
          return AnimatedBuilder(
            animation: _gc,
            builder: (context, child) {
              var page = _g.toDouble();
              if (_gc.hasClients && _gc.position.haveDimensions) {
                page = _gc.page ?? page;
              }
              final d = (page - i).abs().clamp(0.0, 1.0);
              return Opacity(
                opacity: 1 - 0.45 * d,
                child: Transform.scale(scale: 1 - 0.10 * d, child: child),
              );
            },
            child: _GroupPage(
              key: ValueKey(group.user.id),
              group: group,
              isOwn: group.user.id == me.id,
              active: i == _g,
              onNextGroup: _nextGroup,
              onPrevGroup: _prevGroup,
              onClose: _close,
              onRemoveGroup: _removeCurrentGroup,
            ),
          );
        },
      ),
    );
  }
}

class _GroupPage extends ConsumerStatefulWidget {
  const _GroupPage({
    super.key,
    required this.group,
    required this.isOwn,
    required this.active,
    required this.onNextGroup,
    required this.onPrevGroup,
    required this.onClose,
    required this.onRemoveGroup,
  });

  final StoryGroup group;
  final bool isOwn;
  final bool active;
  final VoidCallback onNextGroup;
  final bool Function() onPrevGroup;
  final VoidCallback onClose;
  final VoidCallback onRemoveGroup;

  @override
  ConsumerState<_GroupPage> createState() => _GroupPageState();
}

class _GroupPageState extends ConsumerState<_GroupPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ac;
  late List<Story> _items;
  int _i = 0;
  int _holds = 0;
  int _playToken = 0;
  AudioPlayer? _player;
  final Set<String> _marked = {};
  Offset? _downPos;
  DateTime? _downAt;

  @override
  void initState() {
    super.initState();
    _items = widget.group.items.where((s) => !s.expired).toList();
    final firstNew = _items.indexWhere((s) => !s.viewed);
    _i = (widget.isOwn || firstNew < 0) ? 0 : firstNew;
    _ac = AnimationController(
      vsync: this,
      duration: const Duration(seconds: _storySeconds),
    )..addStatusListener((st) {
        if (st == AnimationStatus.completed) _advance();
      });
    if (_items.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.active) widget.onRemoveGroup();
      });
    } else if (widget.active) {
      _startStory();
    }
  }

  @override
  void didUpdateWidget(covariant _GroupPage old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active) {
      _holds = 0;
      if (_ac.value >= 1.0 || (_items.isNotEmpty && _story.hasAudio)) {
        _ac.value = 0;
      }
      _startStory(fromStart: false);
    } else if (!widget.active && old.active) {
      _ac.stop();
      _stopAudio();
    }
  }

  @override
  void dispose() {
    _playToken++;
    _ac.dispose();
    _player?.dispose();
    super.dispose();
  }

  Story get _story => _items[_i];

  void _startStory({bool fromStart = true}) {
    if (_items.isEmpty) return;
    final s = _story;
    _ac.duration = Duration(
      seconds: s.hasAudio
          ? (s.audioSeconds ?? _storySeconds).clamp(1, 30)
          : _storySeconds,
    );
    if (fromStart) _ac.value = 0;
    _markViewed();
    if (s.hasAudio) {
      _playAudio(s);
    } else {
      _stopAudio();
    }
    if (_holds == 0) _ac.forward();
  }

  Future<void> _playAudio(Story s) async {
    final token = ++_playToken;
    try {
      final url =
          await ref.read(socialRepositoryProvider).storyAudioUrl(s.audioPath!);
      if (url == null || !mounted || token != _playToken || !widget.active) {
        return;
      }
      final p = _player ??= AudioPlayer();
      await p.stop();
      if (!mounted || token != _playToken) return;
      await p.play(UrlSource(url));
      if (_holds > 0 && token == _playToken) await p.pause();
    } catch (_) {}
  }

  void _stopAudio() {
    _playToken++;
    final p = _player;
    if (p != null) {
      p.stop().catchError((Object _) {});
    }
  }

  void _markViewed() {
    final s = _story;
    if (widget.isOwn || !_marked.add(s.id)) return;
    ref.read(socialRepositoryProvider).markStoryViewed(s.id);
    _items[_i] = s.copyWith(viewed: true);
  }

  void _hold() {
    _holds++;
    _ac.stop();
    final p = _player;
    if (p != null) p.pause().catchError((Object _) {});
  }

  void _release() {
    if (_holds > 0) _holds--;
    if (_holds == 0 && widget.active && mounted && _items.isNotEmpty) {
      _ac.forward();
      final p = _player;
      if (p != null && _story.hasAudio) {
        p.resume().catchError((Object _) {});
      }
    }
  }

  void _advance() {
    if (!mounted) return;
    if (_i >= _items.length - 1) {
      widget.onNextGroup();
    } else {
      setState(() => _i++);
      _startStory();
    }
  }

  void _back() {
    if (_i > 0) {
      setState(() => _i--);
      _startStory();
    } else if (!widget.onPrevGroup()) {
      _startStory();
    }
  }

  // ── لمس: ضغط مستمر = إيقاف مؤقت، نقرة سريعة = تنقل ──
  void _onDown(PointerDownEvent e) {
    _downPos = e.position;
    _downAt = DateTime.now();
    _hold();
  }

  void _onUp(PointerUpEvent e) {
    final pos = _downPos;
    final at = _downAt;
    _downPos = null;
    _downAt = null;
    _release();
    if (pos == null || at == null) return;
    final quick = DateTime.now().difference(at).inMilliseconds < 280;
    final still = (e.position - pos).distance < 18;
    if (!quick || !still) return;
    final w = MediaQuery.of(context).size.width;
    // اتجاه القراءة عربي: الجهة اليسرى = التالي
    if (e.position.dx < w / 2) {
      _advance();
    } else {
      _back();
    }
  }

  void _onCancel(PointerCancelEvent e) {
    if (_downPos == null) return;
    _downPos = null;
    _downAt = null;
    _release();
  }

  // ── إجراءات ──
  Future<void> _react(String emoji) async {
    final s = _story;
    final removing = s.myReaction == emoji;
    setState(() {
      _items[_i] = removing
          ? s.copyWith(clearReaction: true)
          : s.copyWith(myReaction: emoji);
    });
    try {
      await ref
          .read(socialRepositoryProvider)
          .reactToStory(s.id, removing ? null : emoji);
    } catch (_) {
      if (!mounted) return;
      setState(() => _items[_i] = s);
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('تعذّر إرسال التفاعل')));
    }
  }

  Future<void> _showViewers() async {
    _hold();
    final s = _story;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _ViewersSheet(storyId: s.id),
    );
    if (mounted) _release();
  }

  Future<void> _delete() async {
    _hold();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف القصة؟'),
        content: const Text('ستُحذف هذه القصة نهائياً ولن يراها أحد.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('حذف')),
        ],
      ),
    );
    if (!mounted) return;
    if (ok != true) {
      _release();
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(socialRepositoryProvider).deleteStory(_story.id);
    } catch (_) {
      messenger
          .showSnackBar(const SnackBar(content: Text('تعذّر حذف القصة')));
      _release();
      return;
    }
    if (!mounted) return;
    ref.invalidate(storiesProvider);
    _stopAudio();
    _items.removeAt(_i);
    _holds = 0;
    if (_items.isEmpty) {
      widget.onRemoveGroup();
    } else {
      setState(() => _i = math.min(_i, _items.length - 1));
      _startStory();
    }
  }

  Future<void> _privacy() async {
    _hold();
    await showStoryPrivacySheet(context);
    if (mounted) _release();
  }

  Future<void> _hideUser() async {
    final u = widget.group.user;
    _hold();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('إخفاء قصص ${u.firstName}؟'),
        content: const Text(
            'لن تظهر لك قصصه، ويمكنك إظهارها لاحقاً من إعدادات خصوصية القصص.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('إخفاء')),
        ],
      ),
    );
    if (!mounted) return;
    if (ok != true) {
      _release();
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(socialRepositoryProvider).setStoriesHidden(u.id, true);
    } catch (_) {
      messenger
          .showSnackBar(const SnackBar(content: Text('تعذّر إخفاء القصص')));
      _release();
      return;
    }
    if (!mounted) return;
    ref.invalidate(storiesProvider);
    _holds = 0;
    widget.onRemoveGroup();
  }

  String _expiryText(Story s) {
    final left = s.expiresAt.difference(DateTime.now());
    if (left.inMinutes < 1) return 'تنتهي الآن';
    if (left.inHours < 1) return 'تنتهي بعد ${toArabicDigits(left.inMinutes)} د';
    return 'تنتهي بعد ${toArabicDigits(left.inHours)} س';
  }

  @override
  Widget build(BuildContext context) {
    if (_items.isEmpty) return const ColoredBox(color: Colors.black);
    final g = widget.group;
    final base = Color(g.user.colorValue);
    final s = _story;

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [base, Colors.black87],
        ),
      ),
      child: Stack(
        children: [
          // المحتوى + اللمس
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onVerticalDragEnd: (d) {
                if ((d.primaryVelocity ?? 0) > 450) widget.onClose();
              },
              child: Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: _onDown,
                onPointerUp: _onUp,
                onPointerCancel: _onCancel,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (s.hasAudio)
                          Container(
                            width: 112,
                            height: 112,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.white24,
                            ),
                            child: const AppIcon(Icons.graphic_eq_rounded,
                                size: 56, color: Colors.white),
                          ),
                        if (s.hasAudio && s.text.isNotEmpty)
                          const SizedBox(height: 24),
                        if (s.text.isNotEmpty)
                          Text(
                            s.text,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 26,
                              fontWeight: FontWeight.w800,
                              height: 1.5,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),

          // الأعلى: شريط التقدم + بيانات صاحب القصة
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                    child: Row(
                      children: [
                        for (var k = 0; k < _items.length; k++)
                          Expanded(
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 2),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(2),
                                child: k == _i
                                    ? AnimatedBuilder(
                                        animation: _ac,
                                        builder: (_, __) =>
                                            LinearProgressIndicator(
                                          value: _ac.value,
                                          minHeight: 3,
                                          backgroundColor: Colors.white30,
                                          valueColor:
                                              const AlwaysStoppedAnimation(
                                                  Colors.white),
                                        ),
                                      )
                                    : LinearProgressIndicator(
                                        value: k < _i ? 1 : 0,
                                        minHeight: 3,
                                        backgroundColor: Colors.white30,
                                        valueColor:
                                            const AlwaysStoppedAnimation(
                                                Colors.white),
                                      ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 4, 0),
                    child: Row(
                      children: [
                        UserAvatar(
                            user: g.user, radius: 20, openProfile: true),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                g.user.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                widget.isOwn
                                    ? '${timeAgoAr(s.createdAt)} · ${_expiryText(s)}'
                                    : timeAgoAr(s.createdAt),
                                style: const TextStyle(
                                    color: Colors.white70, fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                        PopupMenuButton<String>(
                          icon: const AppIcon(Icons.more_vert_rounded,
                              color: Colors.white),
                          onOpened: _hold,
                          onCanceled: _release,
                          onSelected: (v) {
                            _release();
                            switch (v) {
                              case 'delete':
                                _delete();
                              case 'privacy':
                                _privacy();
                              case 'hide':
                                _hideUser();
                            }
                          },
                          itemBuilder: (_) => widget.isOwn
                              ? const [
                                  PopupMenuItem(
                                      value: 'delete',
                                      child: Text('حذف القصة')),
                                  PopupMenuItem(
                                      value: 'privacy',
                                      child: Text('خصوصية القصص')),
                                ]
                              : [
                                  PopupMenuItem(
                                      value: 'hide',
                                      child: Text(
                                          'إخفاء قصص ${g.user.firstName}')),
                                ],
                        ),
                        IconButton(
                          icon: const AppIcon(Icons.close_rounded,
                              color: Colors.white),
                          onPressed: widget.onClose,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          // الأسفل: المشاهدات (لي) أو التفاعل (لغيري)
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: widget.isOwn
                    ? Align(
                        alignment: Alignment.center,
                        child: TextButton.icon(
                          style: TextButton.styleFrom(
                            foregroundColor: Colors.white,
                            backgroundColor: Colors.black38,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 18, vertical: 10),
                          ),
                          onPressed: _showViewers,
                          icon: const AppIcon(Icons.visibility_outlined,
                              color: Colors.white),
                          label: Text(
                            s.viewCount == 0
                                ? 'المشاهدات'
                                : '${toArabicDigits(s.viewCount)} مشاهدة',
                            style:
                                const TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                      )
                    : Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.black38,
                          borderRadius: BorderRadius.circular(32),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            for (final e in _reactionEmojis)
                              GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () => _react(e),
                                child: Padding(
                                  padding: const EdgeInsets.all(6),
                                  child: AnimatedScale(
                                    scale: s.myReaction == e ? 1.35 : 1,
                                    duration:
                                        const Duration(milliseconds: 160),
                                    child: Opacity(
                                      opacity: s.myReaction == null ||
                                              s.myReaction == e
                                          ? 1
                                          : 0.45,
                                      child: Text(e,
                                          style:
                                              const TextStyle(fontSize: 26)),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ViewersSheet extends ConsumerStatefulWidget {
  const _ViewersSheet({required this.storyId});

  final String storyId;

  @override
  ConsumerState<_ViewersSheet> createState() => _ViewersSheetState();
}

class _ViewersSheetState extends ConsumerState<_ViewersSheet> {
  List<StoryViewerInfo>? _list;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await ref.read(socialRepositoryProvider).storyViewers(widget.storyId);
      if (mounted) setState(() => _list = r);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = _list;
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.6,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                list == null
                    ? 'المشاهدات'
                    : 'المشاهدات (${toArabicDigits(list.length)})',
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
          ),
          Expanded(
            child: _failed
                ? const Center(child: Text('تعذّر تحميل المشاهدات'))
                : list == null
                    ? const Center(child: CircularProgressIndicator())
                    : list.isEmpty
                        ? const Center(child: Text('لا توجد مشاهدات بعد'))
                        : ListView.builder(
                            itemCount: list.length,
                            itemBuilder: (context, i) {
                              final v = list[i];
                              return ListTile(
                                leading: UserAvatar(
                                    user: v.user, radius: 20, openProfile: true),
                                title: Text(v.user.name),
                                subtitle: Text(timeAgoAr(v.viewedAt)),
                                trailing: v.reaction == null
                                    ? null
                                    : Text(v.reaction!,
                                        style: const TextStyle(fontSize: 24)),
                              );
                            },
                          ),
          ),
        ],
      ),
    );
  }
}
