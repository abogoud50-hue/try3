import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../app_studio.dart';
import '../../../../core/config/app_links.dart';
import '../../../../data/models/post.dart';

/// مشاركة المنشور عبر نافذة المشاركة في الهاتف.
Future<void> sharePost(BuildContext context, Post post) async {
  final app = AppStudio.config.value.appName;
  final text = post.text.trim();
  final body = '${post.author.name} (@${post.author.handle}) على $app:\n\n'
      '${text.isEmpty ? '' : '$text\n\n'}${AppLinks.post(post.id)}';
  try {
    await Share.share(body.trim());
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('تعذّرت المشاركة')));
    }
  }
}
