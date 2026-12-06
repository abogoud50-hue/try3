import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/icons/app_icons.dart';
import '../../../../data/models/post.dart';
import '../../../../data/providers.dart';
import '../../../profile/application/my_posts_notifier.dart';
import '../../application/feed_notifier.dart';

/// خيارات المنشور (قائمة الثلاث نقاط).
Future<void> showPostOptions(BuildContext context, Post post) async {
  final container = ProviderScope.containerOf(context);
  final messenger = ScaffoldMessenger.of(context);
  final isMine = container.read(currentUserProvider).id == post.author.id;

  void toast(String m) => messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(m)));

  final action = await showModalBottomSheet<String>(
    useRootNavigator: true,
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (post.text.trim().isNotEmpty)
            ListTile(
              leading: const AppIcon(Icons.copy_rounded),
              title: const Text('نسخ النص'),
              onTap: () => Navigator.pop(ctx, 'copy'),
            ),
          if (!isMine)
            ListTile(
              leading: const AppIcon(Icons.visibility_off_outlined),
              title: const Text('إخفاء هذا المنشور'),
              onTap: () => Navigator.pop(ctx, 'hide'),
            ),
          if (isMine)
            ListTile(
              leading: const AppIcon(Icons.delete_outline_rounded,
                  color: Colors.redAccent),
              title: const Text('حذف المنشور',
                  style: TextStyle(color: Colors.redAccent)),
              onTap: () => Navigator.pop(ctx, 'delete'),
            ),
        ],
      ),
    ),
  );

  switch (action) {
    case 'copy':
      await Clipboard.setData(ClipboardData(text: post.text));
      toast('تم نسخ النص');
    case 'hide':
      container.read(feedProvider.notifier).hide(post.id);
      toast('تم إخفاء المنشور');
    case 'delete':
      if (!context.mounted) return;
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('حذف المنشور؟'),
          content: const Text('لا يمكن التراجع عن الحذف.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('إلغاء')),
            TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('حذف')),
          ],
        ),
      );
      if (ok != true) return;
      try {
        await container.read(feedProvider.notifier).deletePost(post.id);
        container.invalidate(myProfileProvider);
        container.invalidate(myPostsProvider);
        toast('تم حذف المنشور');
      } catch (_) {
        toast('تعذّر حذف المنشور');
      }
  }
}
