import 'package:flutter/material.dart';

import '../../../core/theme/theme_x.dart';

/// ثيم محادثة مشترك بين الطرفين (يُحفظ لكل ثنائي في chat_themes).
class ChatTheme {
  const ChatTheme({
    required this.id,
    required this.name,
    required this.accent,
    this.bgLight,
    this.otherLight,
    this.fgLight,
    this.bgDark,
    this.otherDark,
    this.fgDark,
    this.alwaysDark = false,
  });

  final String id;
  final String name;
  final Color accent;
  final Color? bgLight, otherLight, fgLight;
  final Color? bgDark, otherDark, fgDark;

  /// ثيم داكن في الوضعين (مثل «سهر»).
  final bool alwaysDark;

  /// الثيم الافتراضي: لا يغيّر شيئاً (يبقى كل شيء بحسب الاستوديو).
  bool get isDefault => id == 'default';

  bool _dark(bool systemDark) => alwaysDark || systemDark;

  Color? bg(bool d) => _dark(d) ? (bgDark ?? bgLight) : bgLight;
  Color? otherBg(bool d) => _dark(d) ? (otherDark ?? otherLight) : otherLight;
  Color? otherFg(bool d) => _dark(d) ? (fgDark ?? fgLight) : fgLight;

  static const all = <ChatTheme>[
    ChatTheme(id: 'default', name: 'افتراضي', accent: Color(0xFF0F766E)),
    ChatTheme(
      id: 'ramadan',
      name: 'رمضان',
      accent: Color(0xFFB45309),
      bgLight: Color(0xFFFBF3E4),
      otherLight: Color(0xFFF3E6CC),
      fgLight: Color(0xFF3B2A0E),
      bgDark: Color(0xFF241C0E),
      otherDark: Color(0xFF3A2E18),
      fgDark: Color(0xFFF6E9CF),
    ),
    ChatTheme(
      id: 'blue',
      name: 'مباراة الهلال',
      accent: Color(0xFF1D4ED8),
      bgLight: Color(0xFFEEF3FD),
      otherLight: Color(0xFFDDE7FA),
      fgLight: Color(0xFF14213D),
      bgDark: Color(0xFF0F1727),
      otherDark: Color(0xFF1C2A48),
      fgDark: Color(0xFFE3EBFB),
    ),
    ChatTheme(
      id: 'national',
      name: 'اليوم الوطني',
      accent: Color(0xFF166534),
      bgLight: Color(0xFFEEF7F0),
      otherLight: Color(0xFFDCEFE1),
      fgLight: Color(0xFF11291A),
      bgDark: Color(0xFF0F1C14),
      otherDark: Color(0xFF1B3324),
      fgDark: Color(0xFFDEF2E4),
    ),
    ChatTheme(
      id: 'night',
      name: 'سهر',
      accent: Color(0xFF8B5CF6),
      bgLight: Color(0xFF16131F),
      otherLight: Color(0xFF26213A),
      fgLight: Color(0xFFECE8F8),
      alwaysDark: true,
    ),
  ];

  static ChatTheme byId(String? id) =>
      all.firstWhere((t) => t.id == id, orElse: () => all.first);
}

/// قائمة سفلية لاختيار ثيم المحادثة (يراه الطرفان).
Future<void> showChatThemeSheet(
  BuildContext context, {
  required String current,
  required ValueChanged<ChatTheme> onPick,
}) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('ثيم المحادثة',
                style: ctx.textStyles.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w900)),
            const SizedBox(height: 4),
            Text('يراه الطرفان ويتغيّر عند الاثنين.',
                style: TextStyle(color: ctx.muted, fontSize: 13)),
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final t in ChatTheme.all)
                  ChoiceChip(
                    selected: t.id == current,
                    avatar: CircleAvatar(backgroundColor: t.accent, radius: 7),
                    label: Text(t.name),
                    onSelected: (_) {
                      Navigator.of(ctx).pop();
                      onPick(t);
                    },
                  ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
