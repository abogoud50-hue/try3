import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../app_studio.dart';
import '../../../../core/config/app_links.dart';
import '../../../../data/models/post.dart';

/// هل توجد نافذة مشاركة أصلية؟ في التطبيق نعم، وفي الويب فقط على متصفحات
/// الهاتف. أما متصفح الحاسوب فيفتح بريداً بدل المشاركة، فنكتفي بنسخ الرابط.
bool get _hasNativeShare {
  if (!kIsWeb) return true;
  return defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;
}

/// مشاركة المنشور: نافذة المشاركة إن وُجدت، وإلا نسخ الرابط.
Future<void> sharePost(BuildContext context, Post post) async {
  final app = AppStudio.config.value.appName;
  final text = post.text.trim();
  final link = AppLinks.post(post.id);
  final body = '${post.author.name} (@${post.author.handle}) على $app:\n\n'
      '${text.isEmpty ? '' : '$text\n\n'}$link';

  if (_hasNativeShare) {
    try {
      await Share.share(body.trim());
      return;
    } catch (_) {
      // نكمل بنسخ الرابط
    }
  }

  final messenger = ScaffoldMessenger.of(context);
  try {
    await Clipboard.setData(ClipboardData(text: link));
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('تم نسخ رابط المنشور')));
  } catch (_) {
    messenger.showSnackBar(const SnackBar(content: Text('تعذّرت المشاركة')));
  }
}
