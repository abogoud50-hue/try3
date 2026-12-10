import 'package:flutter/material.dart';

import '../../../core/icons/app_icons.dart';
import '../../../core/theme/theme_x.dart';
import 'blocked_accounts_screen.dart';
import 'chat_archive.dart';

/// القائمة الجانبية لإعدادات الدردشات (تُفتح من أيقونة الإعدادات).
class ChatSettingsDrawer extends StatelessWidget {
  const ChatSettingsDrawer({super.key});

  @override
  Widget build(BuildContext context) {
    final nav = Navigator.of(context, rootNavigator: true);
    final messenger = ScaffoldMessenger.of(context);
    void soon(String feature) => messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
          SnackBar(content: Text('$feature: قريباً في المرحلة القادمة')));

    Widget tile(IconData icon, String title, VoidCallback onTap) => ListTile(
          leading: AppIcon(icon, color: context.colors.primary),
          title: Text(title,
              style: const TextStyle(fontWeight: FontWeight.w700)),
          onTap: () {
            Navigator.of(context).pop(); // يغلق القائمة
            onTap();
          },
        );

    return Drawer(
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
              child: Row(
                children: [
                  AppIcon(Icons.settings_outlined,
                      color: context.colors.primary),
                  const SizedBox(width: 10),
                  Text('إعدادات الدردشات',
                      style: context.textStyles.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w900)),
                ],
              ),
            ),
            const Divider(height: 1),
            tile(Icons.groups_2_outlined, 'دردشة جماعية',
                () => soon('الدردشة الجماعية')),
            tile(Icons.campaign_outlined, 'رسالة جماعية',
                () => soon('الرسالة الجماعية')),
            tile(Icons.archive_outlined, 'الأرشيف', () {
              nav.push(MaterialPageRoute(
                  builder: (_) => const ArchivedChatsScreen()));
            }),
            tile(Icons.block_rounded, 'الحسابات المحظورة', () {
              nav.push(MaterialPageRoute(
                  builder: (_) => const BlockedAccountsScreen()));
            }),
          ],
        ),
      ),
    );
  }
}
