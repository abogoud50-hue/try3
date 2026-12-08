import 'package:flutter/material.dart';

import '../../../app_studio.dart';
import '../../../core/theme/theme_x.dart';
import '../../../core/utils/arabic_numbers.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../data/models/conversation.dart';

// ============================================================
//  عناصر الرسائل المشتركة: تُستعمل في الشاشات الحقيقية وفي معاينة
//  الاستوديو بالكود نفسه، فكل تعديل في «الرسائل» ينعكس عليهما معاً.
// ============================================================

/// لون كتابة مقروء فوق خلفية معيّنة.
Color readableOn(Color bg) =>
    ThemeData.estimateBrightnessForColor(bg) == Brightness.dark
        ? Colors.white
        : const Color(0xFF111111);

/// صف محادثة في قائمة الرسائل.
class ConversationTileView extends StatelessWidget {
  const ConversationTileView(
      {super.key, required this.conversation, this.onTap, this.openProfile = true});

  final Conversation conversation;
  final VoidCallback? onTap;
  final bool openProfile;

  @override
  Widget build(BuildContext context) => StudioBuilder(builder: (context, cfg) {
        final cs = context.colors;
        final b = Theme.of(context).brightness;
        final hasUnread = conversation.unread > 0;
        final padH = cfg.dbl('msRowPadH');
        final badge = cfg.modeColor('msBadgeColor', b, cs.primary);
        final tint = cfg.dbl('msUnreadTint').round().clamp(0, 80);
        final showPreview = cfg.flag('msShowPreview');
        final showTime = cfg.flag('msShowTime');
        final boldUnread = cfg.flag('msUnreadBold');

        return Container(
          color: hasUnread && tint > 0 ? cs.primary.withAlpha(tint) : null,
          child: ListTile(
            contentPadding:
                EdgeInsets.symmetric(horizontal: padH, vertical: cfg.dbl('msRowPadV')),
            leading: UserAvatar(
                user: conversation.user,
                radius: cfg.dbl('msAvatarRadius'),
                openProfile: openProfile),
            title: Text(
              conversation.user.name,
              style: TextStyle(
                  fontWeight: FontWeight.w800, fontSize: cfg.dbl('msNameSize')),
            ),
            subtitle: showPreview
                ? Text(
                    conversation.lastMessage,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: cfg.dbl('msPreviewSize'),
                      color: hasUnread ? cs.onSurface : context.muted,
                      fontWeight: hasUnread && boldUnread
                          ? FontWeight.w700
                          : FontWeight.w400,
                    ),
                  )
                : null,
            trailing: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (showTime)
                  Text(
                    conversation.time,
                    style: TextStyle(
                        fontSize: cfg.dbl('msTimeSize'), color: context.muted),
                  ),
                if (showTime) const SizedBox(height: 6),
                if (hasUnread)
                  Container(
                    constraints: const BoxConstraints(minWidth: 22),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: badge,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      toArabicDigits(conversation.unread),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: readableOn(badge),
                        fontSize: cfg.dbl('msBadgeSize'),
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  )
                else if (showTime)
                  const SizedBox(height: 20),
              ],
            ),
            onTap: onTap,
          ),
        );
      });
}

/// فقاعة رسالة واحدة.
class ChatBubble extends StatelessWidget {
  const ChatBubble(
      {super.key, required this.mine, required this.text, this.time, this.maxWidth});

  final bool mine;
  final String text;
  final DateTime? time;

  /// أقصى عرض بالبكسل؛ null = نسبة الاستوديو من عرض الشاشة.
  final double? maxWidth;

  static String _hm(DateTime t) {
    final h = t.hour.toString().padLeft(2, '0');
    final m = t.minute.toString().padLeft(2, '0');
    return toArabicDigits('$h:$m');
  }

  @override
  Widget build(BuildContext context) => StudioBuilder(builder: (context, cfg) {
        final cs = context.colors;
        final b = Theme.of(context).brightness;
        final dark = b == Brightness.dark;

        final mineBg = cfg.modeColor('chMineBg', b, cs.primary);
        final mineFg = cfg.modeColor('chMineText', b,
            cfg.hasModeColor('chMineBg', dark) ? readableOn(mineBg) : cs.onPrimary);
        final otherBg = cfg.modeColor('chOtherBg', b, cs.surfaceContainerHighest);
        final otherFg = cfg.modeColor('chOtherText', b,
            cfg.hasModeColor('chOtherBg', dark) ? readableOn(otherBg) : cs.onSurface);
        final bg = mine ? mineBg : otherBg;
        final fg = mine ? mineFg : otherFg;
        final w = maxWidth ??
            MediaQuery.of(context).size.width * cfg.dbl('chMaxWidth');

        return Align(
          alignment:
              mine ? AlignmentDirectional.centerStart : AlignmentDirectional.centerEnd,
          child: Container(
            margin: EdgeInsets.symmetric(vertical: cfg.dbl('chBubbleGap')),
            padding: EdgeInsets.symmetric(
                horizontal: cfg.dbl('chPadH'), vertical: cfg.dbl('chPadV')),
            constraints: BoxConstraints(maxWidth: w),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(cfg.dbl('chBubbleRadius')),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  text,
                  style: TextStyle(
                    color: fg,
                    fontSize: cfg.dbl('chTextSize'),
                    height: cfg.dbl('chLineHeight'),
                  ),
                ),
                if (cfg.flag('chShowTime') && time != null) ...[
                  const SizedBox(height: 3),
                  Text(
                    _hm(time!),
                    style: TextStyle(
                        color: fg.withAlpha(150), fontSize: cfg.dbl('chTimeSize')),
                  ),
                ],
              ],
            ),
          ),
        );
      });
}

/// شريط الكتابة في أسفل المحادثة (حقل + زر إرسال).
class ChatInputBar extends StatelessWidget {
  const ChatInputBar({
    super.key,
    required this.controller,
    required this.onSend,
    this.onChanged,
    this.sending = false,
    this.enabled = true,
  });

  final TextEditingController controller;
  final VoidCallback onSend;
  final ValueChanged<String>? onChanged;
  final bool sending, enabled;

  @override
  Widget build(BuildContext context) => StudioBuilder(builder: (context, cfg) {
        final cs = context.colors;
        final b = Theme.of(context).brightness;
        final fill = cfg.modeColor('chInputBg', b, cs.onSurface.withAlpha(12));
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 8, 8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: controller,
                  onChanged: onChanged,
                  enabled: enabled,
                  maxLength: cfg.dbl('chMaxLength').round(),
                  decoration: InputDecoration(
                    hintText: cfg.str('chInputHint'),
                    counterText: '',
                    fillColor: fill,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(cfg.dbl('chInputRadius')),
                      borderSide: BorderSide.none,
                    ),
                  ),
                  onSubmitted: (_) => onSend(),
                ),
              ),
              FlyingSendButton(
                controller: controller,
                onPressed: sending || !enabled ? null : onSend,
                color: cfg.modeColor('chSendIconColor', b, cs.primary),
                size: cfg.dbl('chSendIconSize'),
              ),
            ],
          ),
        );
      });
}

/// أيقونة زر «محادثة جديدة» بحسب اختيار الاستوديو.
IconData newChatIcon(AppCfg cfg) => switch (cfg.str('msNewIcon')) {
      'add' => Icons.add_comment_outlined,
      'chat' => Icons.chat_bubble_outline_rounded,
      _ => Icons.edit_square,
    };

/// تلميح فارغ موحّد.
Widget chatHint(BuildContext context, String text) => Center(
      child: Text(text, style: TextStyle(color: context.muted)),
    );
