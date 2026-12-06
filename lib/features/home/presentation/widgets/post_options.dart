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
          if (isMine)
            ListTile(
              leading: AppIcon(post.visibility == 'friends'
                  ? Icons.group_rounded
                  : Icons.public_rounded),
              title: const Text('تعديل الخصوصية'),
              subtitle:
                  Text(post.visibility == 'friends' ? 'الأصدقاء' : 'للجميع'),
              onTap: () => Navigator.pop(ctx, 'privacy'),
            ),
          if (post.text.trim().isNotEmpty)
            ListTile(
              leading: const AppIcon(Icons.copy_rounded),
              title: const Text('نسخ نص المنشور'),
              onTap: () => Navigator.pop(ctx, 'copy'),
            ),
          ListTile(
            leading: const AppIcon(Icons.visibility_off_outlined),
            title: const Text('إخفاء هذا المنشور'),
            onTap: () => Navigator.pop(ctx, 'hide'),
          ),
          ListTile(
            leading: const AppIcon(Icons.flag_outlined),
            title: const Text('إبلاغ عن المنشور'),
            onTap: () => Navigator.pop(ctx, 'report'),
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
    case 'privacy':
      if (!context.mounted) return;
      final v = await showModalBottomSheet<String>(
        useRootNavigator: true,
        context: context,
        showDragHandle: true,
        builder: (ctx) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final e in const {
                'public': ('للجميع', Icons.public_rounded),
                'friends': ('الأصدقاء', Icons.group_rounded),
              }.entries)
                ListTile(
                  leading: AppIcon(e.value.$2),
                  title: Text(e.value.$1),
                  trailing: post.visibility == e.key
                      ? const AppIcon(Icons.check_rounded)
                      : null,
                  onTap: () => Navigator.pop(ctx, e.key),
                ),
            ],
          ),
        ),
      );
      if (v == null || v == post.visibility) return;
      try {
        await container.read(feedProvider.notifier).setVisibility(post.id, v);
        container.read(myPostsProvider.notifier).setVisibilityLocal(post.id, v);
        toast(v == 'friends'
            ? 'أصبح المنشور للأصدقاء فقط'
            : 'أصبح المنشور للجميع');
      } catch (_) {
        toast('تعذّر تعديل الخصوصية. تأكد من تشغيل update13.sql');
      }
    case 'report':
      if (!context.mounted) return;
      const reasons = [
        'محتوى مسيء أو كراهية',
        'تحرّش أو تنمّر',
        'رسائل مزعجة أو إعلانات',
        'معلومات مضلّلة',
        'سبب آخر',
      ];
      final reason = await showModalBottomSheet<String>(
        useRootNavigator: true,
        context: context,
        showDragHandle: true,
        builder: (ctx) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text('سبب الإبلاغ',
                    style:
                        TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              ),
              for (final r in reasons)
                ListTile(title: Text(r), onTap: () => Navigator.pop(ctx, r)),
            ],
          ),
        ),
      );
      if (reason == null) return;
      try {
        await container.read(postRepositoryProvider).reportPost(post.id, reason);
        toast('تم إرسال البلاغ، شكراً لك');
      } catch (_) {
        toast('تعذّر إرسال البلاغ. تأكد من تشغيل update13.sql');
      }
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
