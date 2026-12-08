import 'package:flutter/material.dart';

/// TabBarView دائري: السحب بعد آخر تبويب يعود إلى الأول والعكس.
class LoopTabBarView extends StatefulWidget {
  const LoopTabBarView({super.key, required this.children});

  final List<Widget> children;

  @override
  State<LoopTabBarView> createState() => _LoopTabBarViewState();
}

class _LoopTabBarViewState extends State<LoopTabBarView> {
  double _over = 0;

  bool _onScroll(ScrollNotification n) {
    if (n.depth != 0) return false;
    if (n is ScrollStartNotification) _over = 0;
    if (n is OverscrollNotification && n.dragDetails != null) {
      _over += n.overscroll;
    }
    if (n is ScrollEndNotification && _over.abs() > 40) {
      final c = DefaultTabController.of(context);
      final target = _over > 0 ? 0 : c.length - 1;
      _over = 0;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) c.animateTo(target);
      });
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => NotificationListener<ScrollNotification>(
        onNotification: _onScroll,
        child: TabBarView(
          physics: const ClampingScrollPhysics(),
          children: widget.children,
        ),
      );
}
