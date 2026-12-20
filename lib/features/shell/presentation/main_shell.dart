import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app_studio.dart';
import '../../../core/theme/theme_x.dart';
import '../../../core/utils/arabic_numbers.dart';
import '../../../core/utils/tab_refresh.dart';
import '../../../core/widgets/elastic.dart';
import '../../../core/widgets/platform_drawer.dart';
import '../../../data/providers.dart';
import '../../home/presentation/widgets/composer_screen.dart';
import '../../../core/icons/app_icons.dart';

const _kBranchIds = ['home', 'explore', 'messages', 'profile'];

/// سجل الأقسام المزارة: زر الرجوع يعود للقسم السابق خطوة بخطوة.
final List<int> _tabHistory = [];
final _navKeys = List.generate(_kBranchIds.length, (_) => GlobalKey());
int _lastTapBranch = -1;
DateTime _lastTapAt = DateTime.fromMillisecondsSinceEpoch(0);

/// ضغطتان متتاليتان على أيقونة القسم الحالي = تحديث الشاشة.
void _refreshBranch(WidgetRef ref, int branch) {
  switch (_kBranchIds[branch]) {
    case 'home':
      homeReselect.value++;
    case 'explore':
      ref.invalidate(trendingProvider);
      ref.invalidate(suggestedUsersProvider);
      ref.invalidate(explorePeopleProvider);
      ref.invalidate(exploreCommunitiesProvider);
      ref.invalidate(followingIdsProvider);
    case 'messages':
      ref.invalidate(conversationsProvider);
    case 'profile':
      profileReselect.value++;
  }
}

class MainShell extends ConsumerWidget {
  const MainShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(unreadMessagesProvider);
    final index = navigationShell.currentIndex;

    return ValueListenableBuilder<AppCfg>(
      valueListenable: AppStudio.config,
      builder: (context, cfg, _) {
        List<SectionCfg> known(bool onlyVisible) => cfg.sections
            .where((s) => _kBranchIds.contains(s.id) && (!onlyVisible || s.visible))
            .toList();
        var secs = known(true);
        if (secs.length < 2) secs = known(false);
        if (secs.length < 2) secs = AppCfg.defaults().sections;
        final sel = secs.indexWhere((s) => _kBranchIds.indexOf(s.id) == index);

        return _scaffold(context, ref, index, secs, sel < 0 ? 0 : sel, unread);
      },
    );
  }

  Widget _scaffold(
      BuildContext context, WidgetRef ref, int index, List<SectionCfg> secs, int selected,
      int unread) {
    return PopScope(
      canPop: index == 0 && _tabHistory.isEmpty,
      // ignore: deprecated_member_use
      onPopInvoked: (didPop) {
        if (didPop) return;
        final back = _tabHistory.isNotEmpty ? _tabHistory.removeLast() : 0;
        navigationShell.goBranch(back);
      },
      child: Scaffold(
      key: appDrawerKey,
      drawer: const PlatformDrawer(current: AppPlatform.nadim),
      body: _SwipeSections(
        onSwipe: (step) {
          final b = _kBranchIds.indexOf(secs[(selected + step) % secs.length].id);
          _tabHistory
            ..remove(b)
            ..add(index);
          if (_tabHistory.length > 8) _tabHistory.removeAt(0);
          navigationShell.goBranch(b);
        },
        child: navigationShell,
      ),
      floatingActionButton: index == 0 && AppStudio.config.value.flag('showFab')
          ? DecoratedBox(
              decoration: BoxDecoration(
                gradient: context.brand,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Theme.of(context).colorScheme.primary.withAlpha(90),
                    blurRadius: 18,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: FloatingActionButton(
                backgroundColor: Colors.transparent,
                elevation: 0,
                focusElevation: 0,
                hoverElevation: 0,
                highlightElevation: 0,
                shape: const CircleBorder(),
                onPressed: () => openComposer(context),
                child: AppIcon(Icons.edit_rounded,
                    color: Theme.of(context).colorScheme.onPrimary),
              ),
            )
          : null,
      bottomNavigationBar: _ElasticNav(
        selected: selected,
        keys: [for (final s in secs) _navKeys[_kBranchIds.indexOf(s.id)]],
        bar: NavigationBar(
        backgroundColor: Colors.transparent,
        indicatorColor: Colors.transparent,
        // بلا أي حبّة لمس قديمة: الحبّة المطاطية هي الوحيدة.
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        indicatorShape: const RoundedRectangleBorder(),
        selectedIndex: selected,
        onDestinationSelected: (i) {
          final b = _kBranchIds.indexOf(secs[i].id);
          final now = DateTime.now();
          final double = b == index &&
              _lastTapBranch == b &&
              now.difference(_lastTapAt) < const Duration(milliseconds: 700);
          _lastTapBranch = b;
          _lastTapAt = now;
          navigationShell.goBranch(b, initialLocation: b == index);
          if (b != index) {
            _tabHistory
              ..remove(b)
              ..add(index);
            if (_tabHistory.length > 8) _tabHistory.removeAt(0);
          }
          if (double) {
            _lastTapBranch = -1;
            _refreshBranch(ref, b);
          }
        },
        destinations: [
          for (final s in secs)
            NavigationDestination(
              icon: SizedBox(
                key: _navKeys[_kBranchIds.indexOf(s.id)],
                child: s.id == 'messages'
                  ? Badge(
                      isLabelVisible: unread > 0,
                      label: Text(toArabicDigits(unread)),
                      child: AppIcon(kIcons[s.icon] ?? Icons.star),
                    )
                  : AppIcon(kIcons[s.icon] ?? Icons.star),
              ),
              label: s.title,
            ),
        ],
      ),
      ),
      ),
    );
  }
}

/// التنقل بين الأقسام الرئيسية بالسحب الأفقي، بشكل دائري.
/// بلا حركة انزلاق للمحتوى: الحركة الوحيدة هي الحبّة المطاطية في الشريط السفلي.
class _SwipeSections extends StatefulWidget {
  const _SwipeSections({required this.onSwipe, required this.child});

  final ValueChanged<int> onSwipe;
  final Widget child;

  @override
  State<_SwipeSections> createState() => _SwipeSectionsState();
}

class _SwipeSectionsState extends State<_SwipeSections> {
  double _drag = 0;

  void _end(DragEndDetails d) {
    final v = d.primaryVelocity ?? 0;
    final move = v.abs() > 300 ? v : (_drag.abs() > 70 ? _drag : 0.0);
    _drag = 0;
    if (move == 0) return;
    final sign = Directionality.of(context) == TextDirection.rtl ? 1 : -1;
    widget.onSwipe(move * sign > 0 ? 1 : -1);
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.translucent,
        onHorizontalDragStart: (_) => _drag = 0,
        onHorizontalDragUpdate: (d) => _drag += d.delta.dx,
        onHorizontalDragEnd: _end,
        child: widget.child,
      );
}

/// حبّة تنقّل مطاطية: تتمدّد نحو القسم الجديد وتضيق وهي ممطوطة، ثم تتجاوز
/// الهدف قليلاً وترتدّ فوقه. القوة والمدّة والحجم من الاستوديو ← «الحركة».
class _ElasticNav extends StatefulWidget {
  const _ElasticNav(
      {required this.selected, required this.keys, required this.bar});

  final int selected;
  final List<GlobalKey> keys;
  final Widget bar;

  @override
  State<_ElasticNav> createState() => _ElasticNavState();
}

class _ElasticNavState extends State<_ElasticNav>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 620), value: 1);
  final _box = GlobalKey();
  Offset? _from;
  Offset? _to;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  // موضع أيقونة القسم المحدد بعد التخطيط (يصح مع العربية وأي ارتفاع).
  void _measure() {
    if (!mounted) return;
    final box = _box.currentContext?.findRenderObject() as RenderBox?;
    final icon = widget.keys[widget.selected].currentContext?.findRenderObject()
        as RenderBox?;
    if (box == null || icon == null || !icon.attached) return;
    final p =
        box.globalToLocal(icon.localToGlobal(icon.size.center(Offset.zero)));
    if (_to != null && (p - _to!).distance < 1) return;
    setState(() {
      _from = _to ?? p;
      _to = p;
    });
    _c.duration = Duration(
        milliseconds:
            AppStudio.config.value.dbl('moNavMs').round().clamp(200, 2000));
    _c.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
    final theme = Theme.of(context);
    final cfg = AppStudio.config.value;
    final pw = cfg.dbl('moNavPillW');
    final ph = cfg.dbl('moNavPillH');
    final k = elasticStrength();
    return Material(
      color: theme.navigationBarTheme.backgroundColor ??
          theme.colorScheme.surfaceContainer,
      child: Stack(key: _box, children: [
        if (_to != null)
          Positioned.fill(
            child: AnimatedBuilder(
              animation: _c,
              builder: (_, __) {
                final span = elasticSpan(_from!.dx, _to!.dx, _c.value, k);
                final h = ph * (1 - span.squash);
                final barW = (_box.currentContext?.size?.width) ?? 1e9;
                final l = (span.left - pw / 2).clamp(0.0, barW).toDouble();
                final r = (span.right + pw / 2).clamp(0.0, barW).toDouble();
                return Stack(children: [
                  Positioned(
                    left: l,
                    top: _to!.dy - h / 2,
                    width: r - l,
                    height: h,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: theme.navigationBarTheme.indicatorColor ??
                            theme.colorScheme.secondaryContainer,
                        borderRadius: BorderRadius.circular(h / 2),
                      ),
                    ),
                  ),
                ]);
              },
            ),
          ),
        widget.bar,
      ]),
    );
  }
}
