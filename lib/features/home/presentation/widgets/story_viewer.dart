import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app_studio.dart';
import '../../../../core/theme/app_fonts.dart';

import '../../../../core/icons/app_icons.dart';
import '../../../../core/utils/arabic_numbers.dart';
import '../../../../core/utils/time_ago.dart';
import '../../../../core/widgets/user_avatar.dart';
import '../../../../data/models/story.dart';
import '../../../../data/providers.dart';
import 'story_composer_screen.dart';
import 'story_privacy_sheet.dart';
import 'story_style.dart';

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
  await Navigator.of(context, rootNavigator: true).push(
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
  final _menuKey = GlobalKey();
  late List<Story> _items;
  int _i = 0;
  int _holds = 0;
  final Set<String> _marked = {};
  Offset? _downPos;
  DateTime? _downAt;
  // يُضبط عند اللمس على زر «عرض المزيد» كي لا يُعدّ نقرة تنقل بين القصص.
  bool _onMoreArea = false;
  bool _ignoreGesture = false;
  // النص الطويل: يتمدّد في مكانه ويُمرَّر بدل الشاشة المنبثقة.
  bool _expanded = false;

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
      if (_ac.value >= 1.0) _ac.value = 0;
      _startStory(fromStart: false);
    } else if (!widget.active && old.active) {
      _expanded = false;
      _ac.stop();
    }
  }

  @override
  void dispose() {
    _ac.dispose();
    super.dispose();
  }

  Story get _story => _items[_i];

  void _startStory({bool fromStart = true}) {
    if (_items.isEmpty) return;
    _ac.duration = const Duration(seconds: _storySeconds);
    if (fromStart) _ac.value = 0;
    _markViewed();
    if (_holds == 0) _ac.forward();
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
  }

  void _release() {
    if (_holds > 0) _holds--;
    if (_holds == 0 && widget.active && mounted && _items.isNotEmpty) {
      _ac.forward();
    }
  }

  void _collapseText() {
    if (!_expanded) return;
    _expanded = false;
    _release();
  }

  void _advance() {
    if (!mounted) return;
    _collapseText();
    if (_i >= _items.length - 1) {
      widget.onNextGroup();
    } else {
      setState(() => _i++);
      _startStory();
    }
  }

  void _back() {
    _collapseText();
    if (_i > 0) {
      setState(() => _i--);
      _startStory();
    } else if (!widget.onPrevGroup()) {
      _startStory();
    }
  }

  // ── لمس: ضغط مستمر = إيقاف مؤقت، نقرة سريعة = تنقل ──
  void _onDown(PointerDownEvent e) {
    if (_onMoreArea) {
      _onMoreArea = false;
      _ignoreGesture = true;
      return;
    }
    _downPos = e.position;
    _downAt = DateTime.now();
    _hold();
  }

  void _onUp(PointerUpEvent e) {
    if (_ignoreGesture) {
      _ignoreGesture = false;
      return;
    }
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
    if (_ignoreGesture) {
      _ignoreGesture = false;
      return;
    }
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

  /// قصة بنص موضوع يدوياً: الصورة في الوسط والنص بالموضع والحجم اللذين
  /// اختارهما صاحب القصة.
  Widget _customLayout(Story s, Color fg) {
    final cfg = AppStudio.config.value;
    final w = MediaQuery.sizeOf(context).width;
    final fontPx = cfg.dbl(s.hasImage ? 'storyTextSizeImg' : 'storyTextSize') *
        s.textScale *
        storyFontFactor(w);
    return Stack(
      children: [
        if (s.hasImage)
          Positioned.fill(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: Image.network(
                    s.imageUrl!,
                    fit: BoxFit.contain,
                    width: double.infinity,
                    errorBuilder: (_, __, ___) => const AppIcon(
                        Icons.broken_image_outlined,
                        size: 56,
                        color: Colors.white54),
                  ),
                ),
              ),
            ),
          ),
        if (s.text.isNotEmpty)
        Positioned.fill(
          child: Align(
            alignment: Alignment(s.textDx!, s.textDy!),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: w - 64),
              child: Text(
                s.text,
                textAlign: TextAlign.center,
                style: AppFonts.style(
                  s.textFont ?? '',
                  TextStyle(
                    color: s.textColor != null ? Color(s.textColor!) : fg,
                    fontSize: fontPx,
                    fontWeight: FontWeight.w800,
                    height: 1.5,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// نص القصة: يُختصر إذا طال، و«عرض المزيد» يمدّده في مكانه
  /// داخل صندوق قابل للتمرير (بلا شاشة منبثقة).
  Widget _storyText(Story s, Color fg) {
    final cfg = AppStudio.config.value;
    final style = TextStyle(
      color: fg,
      fontSize:
          cfg.dbl(s.hasImage ? 'storyTextSizeImg' : 'storyTextSize'),
      fontWeight: FontWeight.w800,
      height: 1.5,
    );
    final lines =
        cfg.dbl(s.hasImage ? 'storyMoreLinesImg' : 'storyMoreLines').round();
    return LayoutBuilder(builder: (context, c) {
      final painter = TextPainter(
        text: TextSpan(text: s.text, style: style),
        maxLines: lines,
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout(maxWidth: c.maxWidth);
      final over = painter.didExceedMaxLines;
      painter.dispose();

      if (!over) {
        return Text(s.text, textAlign: TextAlign.center, style: style);
      }

      Widget toggle(String label, VoidCallback onTap) => Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (_) => _onMoreArea = true,
            child: TextButton(
              style: TextButton.styleFrom(
                foregroundColor: Colors.white,
                backgroundColor: Colors.black38,
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
              ),
              onPressed: onTap,
              child: Text(label,
                  style: const TextStyle(fontWeight: FontWeight.w800)),
            ),
          );

      if (!_expanded) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              s.text,
              textAlign: TextAlign.center,
              maxLines: lines,
              overflow: TextOverflow.ellipsis,
              style: style,
            ),
            const SizedBox(height: 6),
            toggle('عرض المزيد', () {
              _hold();
              setState(() => _expanded = true);
            }),
          ],
        );
      }

      final maxH = MediaQuery.of(context).size.height * cfg.dbl('storyExpandedHeight');
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // لمس الصندوق لا يُعدّ نقرة تنقّل، والسحب يمرّر النص.
          Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (_) => _onMoreArea = true,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxH),
              child: ShaderMask(
                shaderCallback: (r) => const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    Colors.white,
                    Colors.white,
                    Colors.transparent,
                  ],
                  stops: [0.0, 0.05, 0.93, 1.0],
                ).createShader(r),
                blendMode: BlendMode.dstIn,
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: SizedBox(
                    width: double.infinity,
                    child: Text(s.text,
                        textAlign: TextAlign.center, style: style),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          toggle('عرض أقل', () {
            _collapseText();
            setState(() {});
          }),
        ],
      );
    });
  }

  /// خيارات القصة: شرائح جانب بعض تحت زر القائمة (بشكل شرائح قصتي).
  Future<void> _showOptions() async {
    final box = _menuKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.attached) return;
    final rect = box.localToGlobal(Offset.zero) & box.size;
    final g = widget.group;
    final items = widget.isOwn
        ? const [
            _OptItem('add', Icons.add_circle_outline_rounded, 'إضافة قصة'),
            _OptItem('delete', Icons.delete_outline_rounded, 'حذف القصة'),
            _OptItem('privacy', Icons.lock_outline_rounded, 'الخصوصية'),
          ]
        : [
            _OptItem('hide', Icons.visibility_off_outlined,
                'إخفاء قصص ${g.user.firstName}'),
          ];
    _hold();
    final v = await showGeneralDialog<String>(
      context: context,
      useRootNavigator: true,
      barrierDismissible: true,
      barrierLabel: 'إغلاق',
      barrierColor: Colors.black.withAlpha(40),
      transitionDuration: const Duration(milliseconds: 160),
      pageBuilder: (ctx, _, __) =>
          _StoryOptionsRow(top: rect.bottom + 4, items: items),
      transitionBuilder: (_, anim, __, child) {
        final t = CurvedAnimation(parent: anim, curve: Curves.easeOut);
        return FadeTransition(
          opacity: t,
          child: SlideTransition(
            position: Tween(begin: const Offset(0, -0.08), end: Offset.zero)
                .animate(t),
            child: child,
          ),
        );
      },
    );
    if (!mounted) return;
    _release();
    switch (v) {
      case 'delete':
        _delete();
      case 'add':
        _addStory();
      case 'privacy':
        _privacy();
      case 'hide':
        _hideUser();
    }
  }

  Future<void> _showViewers() async {
    _hold();
    final s = _story;
    await showModalBottomSheet<void>(
      useRootNavigator: true,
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
    _items.removeAt(_i);
    _holds = 0;
    if (_items.isEmpty) {
      widget.onRemoveGroup();
    } else {
      setState(() => _i = math.min(_i, _items.length - 1));
      _startStory();
    }
  }

  Future<void> _addStory() async {
    _hold();
    await showStoryComposer(context);
    if (mounted) _release();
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

  @override
  Widget build(BuildContext context) {
    if (_items.isEmpty) return const ColoredBox(color: Colors.black);
    final g = widget.group;
    final base = Color(g.user.colorValue);
    final s = _story;
    final fg = storyForeground(s.bgColor);

    return DecoratedBox(
      decoration: s.bgColor != null
          ? BoxDecoration(color: Color(s.bgColor!))
          : BoxDecoration(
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
                child: s.hasCustomText && (s.text.isNotEmpty || s.hasImage)
                    ? _customLayout(s, fg)
                    : Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (s.hasImage)
                          Flexible(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(20),
                              child: Image.network(
                                s.imageUrl!,
                                fit: BoxFit.contain,
                                errorBuilder: (_, __, ___) => const AppIcon(
                                    Icons.broken_image_outlined,
                                    size: 56,
                                    color: Colors.white54),
                              ),
                            ),
                          ),
                        if (s.hasImage && s.text.isNotEmpty)
                          const SizedBox(height: 16),
                        if (s.text.isNotEmpty) _storyText(s, fg),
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
                                          backgroundColor: fg.withAlpha(60),
                                          valueColor:
                                              AlwaysStoppedAnimation(fg),
                                        ),
                                      )
                                    : LinearProgressIndicator(
                                        value: k < _i ? 1 : 0,
                                        minHeight: 3,
                                        backgroundColor: fg.withAlpha(60),
                                        valueColor:
                                            AlwaysStoppedAnimation(fg),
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
                                style: TextStyle(
                                  color: fg,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                timeAgoAr(s.createdAt),
                                style: TextStyle(
                                    color: fg.withAlpha(180), fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          key: _menuKey,
                          icon: AppIcon(Icons.more_vert_rounded, color: fg),
                          onPressed: _showOptions,
                        ),
                        IconButton(
                          icon: AppIcon(Icons.close_rounded, color: fg),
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
                            viewsLabel(s.viewCount),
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


class _OptItem {
  const _OptItem(this.value, this.icon, this.label);

  final String value;
  final IconData icon;
  final String label;
}

/// صف خيارات القصة: شرائح جانب بعض (أول خيار في جهة البداية) بحشو معتدل
/// ليتّسع الثلاثة في عرض الشاشة.
class _StoryOptionsRow extends StatelessWidget {
  const _StoryOptionsRow({required this.top, required this.items});

  final double top;
  final List<_OptItem> items;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Stack(
      children: [
        Positioned(
          top: top,
          left: 10,
          right: 10,
          child: Align(
            alignment: AlignmentDirectional.centerEnd,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerEnd,
              child: Material(
                type: MaterialType.transparency,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < items.length; i++) ...[
                      if (i > 0) const SizedBox(width: 6),
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => Navigator.of(context).pop(items[i].value),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 11, vertical: 9),
                          decoration: BoxDecoration(
                            color: cs.surface,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: cs.primary.withAlpha(150)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              AppIcon(items[i].icon, size: 17, color: cs.primary),
                              const SizedBox(width: 5),
                              Text(
                                items[i].label,
                                maxLines: 1,
                                style: TextStyle(
                                  color: cs.primary,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
