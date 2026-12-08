import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/reactions.dart';
import '../../../../core/theme/theme_x.dart';
import '../../../../core/utils/arabic_numbers.dart';
import '../../../../core/widgets/open_profile.dart';
import '../../../../core/widgets/user_avatar.dart';
import '../../../../data/models/app_user.dart';
import '../../../../data/models/post.dart';
import '../../../../data/providers.dart';

Future<void> showLikersSheet(BuildContext context, String postId) {
  return showModalBottomSheet<void>(
    useRootNavigator: true,
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => LikersSheet(postId: postId),
  );
}

/// المتفاعلون: تبويب «الكل» ثم تبويب لكل تفاعل، من الأكثر إلى الأقل.
class LikersSheet extends ConsumerStatefulWidget {
  const LikersSheet({super.key, required this.postId});

  final String postId;

  @override
  ConsumerState<LikersSheet> createState() => _LikersSheetState();
}

class _LikersSheetState extends ConsumerState<LikersSheet> {
  List<PostLiker>? _likers;
  bool _failed = false;
  final Set<String> _following = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list =
          await ref.read(profileRepositoryProvider).likers(widget.postId);
      Set<String> ids = {};
      try {
        ids = await ref.read(socialRepositoryProvider).followingIds();
      } catch (_) {}
      if (mounted) {
        setState(() {
          _likers = list;
          _following
            ..clear()
            ..addAll(ids);
        });
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _toggleFollow(AppUser u) async {
    final on = !_following.contains(u.id);
    setState(() => on ? _following.add(u.id) : _following.remove(u.id));
    try {
      await ref.read(socialRepositoryProvider).setFollow(u.id, on);
      ref.invalidate(followingIdsProvider);
    } catch (_) {
      if (!mounted) return;
      setState(() => on ? _following.remove(u.id) : _following.add(u.id));
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('تعذّرت العملية')));
    }
  }

  /// نفس شكل شريحة «معاينة قصتي» والخصوصية: حدّ وتدوير ٢٠ وحشو واسع.
  /// غير متابَع: ممتلئة بلون التطبيق. متابَع: شفافة بحدّ ونص بلون التطبيق.
  Widget _followChip(bool following, VoidCallback onTap) {
    final c = context.colors.primary;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
          decoration: BoxDecoration(
            color: following ? context.colors.surface : c,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: following ? c.withAlpha(150) : c),
          ),
          child: Text(
            following ? 'أتابع' : 'متابعة',
            style: TextStyle(
              color: following ? c : context.colors.onPrimary,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(PostLiker l, String myId) {
    final u = l.user;
    final r = reactionOf(l.reaction) ?? kReactions.first;
    final lv = l.level.clamp(1, 3).toInt();
    // ارتفاع ثابت: الاسم ٢٢ + فراغ ٤ + سطر الخط ١٦ = ٤٢ داخل صف ٦٨، فمركز
    // الخط عند y=٤٧ ويوضع الإيموجي بحيث يكون مركزه عند الخط تماماً.
    const rowH = 68.0;
    const badge = 22.0;
    const lineY = 47.0;
    return InkWell(
      onTap: () {
        final nav = Navigator.of(context);
        nav.pop();
        openUserProfile(nav.context, u);
      },
      child: SizedBox(
        height: rowH,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              SizedBox(
                width: 48,
                height: rowH,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      child: Center(child: UserAvatar(user: u, radius: 22)),
                    ),
                    PositionedDirectional(
                      end: -6,
                      top: lineY - badge / 2,
                      child: Container(
                        width: badge,
                        height: badge,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: context.colors.surface,
                          shape: BoxShape.circle,
                        ),
                        child: ReactionIcon(r, size: 18),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      height: 22,
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(
                          u.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    SizedBox(
                      height: 16,
                      child: Row(
                        children: [
                          LevelBar(
                            fill: lv.toDouble(),
                            color: r.color,
                            segWidth: 22,
                            height: 4,
                          ),
                          const SizedBox(width: 8),
                          // مرفوعة قليلاً لتصبح بمستوى الخط.
                          Transform.translate(
                            offset: const Offset(0, -1.5),
                            child: Text(
                              kLevelNames[lv - 1],
                              style: TextStyle(
                                color: r.color,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                height: 1.0,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (u.id != myId) ...[
                const SizedBox(width: 8),
                _followChip(_following.contains(u.id), () => _toggleFollow(u)),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _tabLabel(Widget icon, int n) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [icon, const SizedBox(width: 3), Text(toArabicDigits(n))],
      );

  Widget _body(List<PostLiker> all, String myId) {
    if (all.isEmpty) {
      return Center(
        child: Text('لا تفاعلات بعد', style: TextStyle(color: context.muted)),
      );
    }
    final counts = <String, int>{};
    for (final l in all) {
      counts[l.reaction] = (counts[l.reaction] ?? 0) + 1;
    }
    final order = counts.keys.where((k) => reactionOf(k) != null).toList()
      ..sort((a, b) => counts[b]!.compareTo(counts[a]!));

    Widget list(List<PostLiker> items) => ListView(
          children: [for (final l in items) _row(l, myId)],
        );

    return DefaultTabController(
      length: order.length + 1,
      child: Column(
        children: [
          Builder(builder: (context) {
            final tabs = DefaultTabController.of(context);
            return _GelTabs(
              controller: tabs,
              labels: [
                Text('الكل ${toArabicDigits(all.length)}'),
                for (final k in order)
                  _tabLabel(
                      ReactionIcon(reactionOf(k)!, size: 16), counts[k]!),
              ],
            );
          }),
          const SizedBox(height: 4),
          Expanded(
            child: TabBarView(
              children: [
                list(all),
                for (final k in order)
                  list([for (final l in all) if (l.reaction == k) l]),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final likers = _likers;
    final h = MediaQuery.of(context).size.height;
    final wanted = likers == null ? h * 0.5 : 120.0 + likers.length * 72;
    final me = ref.watch(currentUserProvider);
    return SizedBox(
      height: wanted.clamp(h * 0.4, h).toDouble(),
      child: _failed
          ? const Center(child: Text('تعذّر تحميل المتفاعلين'))
          : likers == null
              ? const Center(child: CircularProgressIndicator())
              : _body(likers, me.id),
    );
  }
}

/// تبويبات بحبّة هلامية بلا حاوية: تمدّ طرفاً مدبّباً نحو الصنف الجديد وتبقي
/// خيطاً خلفها حتى تستقر فوقه وتنسحب من السابق.
class _GelTabs extends StatelessWidget {
  const _GelTabs({required this.controller, required this.labels});

  final TabController controller;
  final List<Widget> labels;

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return SizedBox(
      height: 40,
      child: AnimatedBuilder(
        animation: controller.animation!,
        builder: (context, _) {
          final p = controller.animation!.value;
          // من أين وإلى أين: بالضغط (قد يقفز أصنافاً) أو بالتمرير (المجاور).
          final int from, to;
          if (controller.indexIsChanging) {
            from = controller.previousIndex;
            to = controller.index;
          } else {
            from = controller.index;
            to = from + (p >= from ? 1 : -1);
          }
          final t =
              from == to ? 0.0 : ((p - from) / (to - from)).clamp(0.0, 1.0);
          return CustomPaint(
            painter: _GelPainter(
              from: from,
              to: to,
              t: t.toDouble(),
              count: labels.length,
              rtl: rtl,
              color: context.colors.primary,
            ),
            child: Row(
              children: [
                for (var i = 0; i < labels.length; i++)
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => controller.animateTo(i,
                          duration: const Duration(milliseconds: 420),
                          curve: Curves.easeInOut),
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: DefaultTextStyle.merge(
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: p.round() == i
                                  ? context.colors.onPrimary
                                  : context.muted,
                            ),
                            child: labels[i],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _GelPainter extends CustomPainter {
  _GelPainter({
    required this.from,
    required this.to,
    required this.t,
    required this.count,
    required this.rtl,
    required this.color,
  });

  final int from, to, count;
  final double t;
  final bool rtl;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final slot = size.width / count;
    double x(int i) {
      final c = (i + 0.5) * slot;
      return rtl ? size.width - c : c;
    }

    final a = x(from);
    final b = x(to.clamp(0, count - 1).toInt());
    final cy = size.height / 2;
    final stretch = math.sin(math.pi * t);
    // الرأس يسبق والذيل يتأخر فيتكوّن الخيط بينهما.
    final head = a + (b - a) * Curves.easeOutCubic.transform(t);
    final tail = a + (b - a) * Curves.easeInCubic.transform(t);
    final w = math.min(slot, 60.0);
    const h = 30.0;
    final paint = Paint()..color = color;

    void blob(double cx, double k) {
      if (k <= 0.02) return;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(cx, cy), width: w * k, height: h * k),
          Radius.circular(h * k / 2),
        ),
        paint,
      );
    }

    // الحبّة تنسحب من السابق وتكبر فوق الجديد.
    final headK = t == 0 ? 0.0 : 0.45 + 0.55 * t * t;
    final tailK = t == 1 ? 0.0 : 1 - 0.7 * t;
    blob(tail, tailK);
    blob(head, headK);
    if (stretch < 0.01) return;

    final neck = h / 2 * (0.55 - 0.4 * stretch);
    final mid = (head + tail) / 2;
    final th = h / 2 * tailK * 0.9;
    final hh = h / 2 * headK * 0.9;
    canvas.drawPath(
      Path()
        ..moveTo(tail, cy - th)
        ..quadraticBezierTo(mid, cy - neck * 0.3, head, cy - hh)
        ..lineTo(head, cy + hh)
        ..quadraticBezierTo(mid, cy + neck * 0.3, tail, cy + th)
        ..close(),
      paint,
    );
    // الطرف المدبّب في جهة الحركة.
    final dir = (b - a).sign;
    final base = head + dir * (w * headK / 2 - hh);
    canvas.drawPath(
      Path()
        ..moveTo(base, cy - hh)
        ..quadraticBezierTo(base + dir * hh, cy - hh * 0.6,
            base + dir * (hh + 16 * stretch), cy)
        ..quadraticBezierTo(base + dir * hh, cy + hh * 0.6, base, cy + hh)
        ..close(),
      paint,
    );
  }

  @override
  bool shouldRepaint(_GelPainter o) =>
      o.t != t || o.from != from || o.to != to || o.color != color;
}
