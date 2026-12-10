import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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
      {super.key,
      required this.conversation,
      this.onTap,
      this.onLongPress,
      this.openProfile = true});

  final Conversation conversation;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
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
            onLongPress: onLongPress,
          ),
        );
      });
}

/// المقتبس من رسالة سابقة داخل فقاعة الرد.
class ChatQuote {
  const ChatQuote({required this.name, required this.text});
  final String name;
  final String text;
}

/// حالة القراءة للرسائل المرسلة منّي.
enum ChatReadState { none, sent, read }

/// فقاعة رسالة واحدة. عند تمرير [onReply] يصبح الرد بالسحب أو بالضغط المزدوج:
/// رسائل الطرف الآخر تُسحب نحو اليمين، ورسائلي نحو اليسار.
class ChatBubble extends StatelessWidget {
  const ChatBubble({
    super.key,
    required this.mine,
    required this.text,
    this.time,
    this.maxWidth,
    this.avatar,
    this.reserveAvatar = false,
    this.quote,
    this.readState = ChatReadState.none,
    this.onReply,
    this.edited = false,
    this.bubbleKey,
    this.onLongPressStart,
    this.onLongPressMoveUpdate,
    this.onLongPressEnd,
    this.onLongPressCancel,
  });

  final bool mine;
  final String text;
  final DateTime? time;

  /// أقصى عرض بالبكسل؛ null = نسبة الاستوديو من عرض الشاشة.
  final double? maxWidth;

  /// صورة الطرف الآخر بجانب الفقاعة (قطر 28).
  final Widget? avatar;

  /// يحجز مكان الصورة دون رسمها، ليبقى محاذاة الرسائل المتتالية واحدة.
  final bool reserveAvatar;

  final ChatQuote? quote;
  final ChatReadState readState;
  final VoidCallback? onReply;

  /// الرسالة عُدِّلت: تظهر كلمة «معدّلة» قبل الوقت.
  final bool edited;

  /// مفتاح RepaintBoundary حول الفقاعة (للقطة قائمة الضغط المطوّل).
  final GlobalKey? bubbleKey;
  final void Function(LongPressStartDetails)? onLongPressStart;
  final void Function(LongPressMoveUpdateDetails)? onLongPressMoveUpdate;
  final void Function(LongPressEndDetails)? onLongPressEnd;
  final VoidCallback? onLongPressCancel;

  static const double _avatarSlot = 28 + 6;

  static String _hm(DateTime t) {
    final h = t.hour.toString().padLeft(2, '0');
    final m = t.minute.toString().padLeft(2, '0');
    return toArabicDigits('$h:$m');
  }

  Widget _ticks(Color bg, Color fg) {
    if (readState == ChatReadState.none) return const SizedBox.shrink();
    final read = readState == ChatReadState.read;
    final readColor = bg.computeLuminance() < 0.6
        ? const Color(0xFF4FC3F7)
        : const Color(0xFF1976D2);
    return Icon(
      read ? Icons.done_all_rounded : Icons.done_rounded,
      size: 15,
      color: read ? readColor : fg.withAlpha(150),
    );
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
        final hasAvatarSlot = !mine && (avatar != null || reserveAvatar);
        final w = (maxWidth ??
                MediaQuery.of(context).size.width * cfg.dbl('chMaxWidth')) -
            (hasAvatarSlot ? _avatarSlot : 0);
        final showTime = cfg.flag('chShowTime') && time != null;
        final showMeta =
            showTime || edited || readState != ChatReadState.none;

        Widget bubble = Container(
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
              if (quote != null) _QuoteBlock(quote: quote!, fg: fg),
              Text(
                text,
                style: TextStyle(
                  color: fg,
                  fontSize: cfg.dbl('chTextSize'),
                  height: cfg.dbl('chLineHeight'),
                ),
              ),
              if (showMeta) ...[
                const SizedBox(height: 3),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (edited)
                      Text(
                        showTime ? 'معدّلة · ' : 'معدّلة',
                        style: TextStyle(
                            color: fg.withAlpha(150),
                            fontSize: cfg.dbl('chTimeSize')),
                      ),
                    if (showTime)
                      Text(
                        _hm(time!),
                        style: TextStyle(
                            color: fg.withAlpha(150),
                            fontSize: cfg.dbl('chTimeSize')),
                      ),
                    if ((showTime || edited) &&
                        readState != ChatReadState.none)
                      const SizedBox(width: 4),
                    _ticks(bg, fg),
                  ],
                ),
              ],
            ],
          ),
        );

        if (bubbleKey != null) {
          bubble = RepaintBoundary(key: bubbleKey, child: bubble);
        }
        if (onLongPressStart != null) {
          bubble = GestureDetector(
            behavior: HitTestBehavior.opaque,
            onLongPressStart: onLongPressStart,
            onLongPressMoveUpdate: onLongPressMoveUpdate,
            onLongPressEnd: onLongPressEnd,
            onLongPressCancel: onLongPressCancel,
            child: bubble,
          );
        }
        bubble = Padding(
          padding: EdgeInsets.symmetric(vertical: cfg.dbl('chBubbleGap')),
          child: bubble,
        );

        final avatarSlot = SizedBox(
          width: _avatarSlot,
          child: avatar == null
              ? null
              : Padding(
                  padding: const EdgeInsetsDirectional.only(start: 6),
                  child: avatar,
                ),
        );

        Widget row = Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            bubble,
            if (hasAvatarSlot) avatarSlot,
          ],
        );

        if (onReply != null) {
          row = SwipeToReply(
            // رسائل الطرف الآخر نحو اليمين، ورسائلي نحو اليسار (اتجاه فعلي).
            toRight: !mine,
            onReply: onReply!,
            child: row,
          );
        }

        return Align(
          alignment: mine
              ? AlignmentDirectional.centerStart
              : AlignmentDirectional.centerEnd,
          child: row,
        );
      });
}

class _QuoteBlock extends StatelessWidget {
  const _QuoteBlock({required this.quote, required this.fg});

  final ChatQuote quote;
  final Color fg;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsetsDirectional.fromSTEB(8, 4, 8, 4),
        decoration: BoxDecoration(
          color: fg.withAlpha(28),
          borderRadius: BorderRadius.circular(8),
          border: BorderDirectional(
            start: BorderSide(color: fg.withAlpha(200), width: 3),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              quote.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  color: fg, fontSize: 12, fontWeight: FontWeight.w800),
            ),
            Text(
              quote.text,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: fg.withAlpha(200), fontSize: 12),
            ),
          ],
        ),
      );
}

/// سحب أفقي في اتجاه واحد (فعلي: يمين/يسار) أو ضغط مزدوج ← [onReply].
class SwipeToReply extends StatefulWidget {
  const SwipeToReply({
    super.key,
    required this.child,
    required this.onReply,
    required this.toRight,
  });

  final Widget child;
  final VoidCallback onReply;

  /// true: يُسحب نحو اليمين. false: نحو اليسار.
  final bool toRight;

  @override
  State<SwipeToReply> createState() => _SwipeToReplyState();
}

class _SwipeToReplyState extends State<SwipeToReply> {
  static const _trigger = 56.0;
  static const _max = 72.0;
  double _dx = 0; // قيمة موجبة دائمًا = مقدار السحب في الاتجاه المسموح
  bool _dragging = false;
  bool _fired = false;

  void _update(DragUpdateDetails d) {
    final delta = widget.toRight ? d.delta.dx : -d.delta.dx;
    final next = (_dx + delta).clamp(0.0, _max);
    if (next >= _trigger && !_fired) {
      _fired = true;
      HapticFeedback.selectionClick();
    }
    setState(() {
      _dragging = true;
      _dx = next;
    });
  }

  void _end([DragEndDetails? _]) {
    final fire = _dx >= _trigger;
    setState(() {
      _dragging = false;
      _dx = 0;
      _fired = false;
    });
    if (fire) widget.onReply();
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    final sign = widget.toRight ? 1.0 : -1.0;
    final progress = (_dx / _trigger).clamp(0.0, 1.0);
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onDoubleTap: widget.onReply,
      onHorizontalDragUpdate: _update,
      onHorizontalDragEnd: _end,
      onHorizontalDragCancel: _end,
      child: Stack(
        alignment: widget.toRight
            ? Alignment.centerLeft
            : Alignment.centerRight,
        children: [
          Positioned.fill(
            child: Align(
              alignment: widget.toRight
                  ? Alignment.centerLeft
                  : Alignment.centerRight,
              child: Opacity(
                opacity: progress,
                child: Transform.scale(
                  scale: 0.6 + 0.4 * progress,
                  child: Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: cs.primary.withAlpha(30),
                    ),
                    child: Icon(Icons.reply_rounded,
                        size: 18, color: cs.primary),
                  ),
                ),
              ),
            ),
          ),
          AnimatedContainer(
            duration:
                _dragging ? Duration.zero : const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            transform: Matrix4.translationValues(sign * _dx, 0, 0),
            child: widget.child,
          ),
        ],
      ),
    );
  }
}

/// شريط «الرد على…» فوق حقل الكتابة.
class ReplyBar extends StatelessWidget {
  const ReplyBar({
    super.key,
    required this.name,
    required this.text,
    required this.onClose,
    this.title,
  });

  final String name;
  final String text;
  final VoidCallback onClose;

  /// عنوان الشريط؛ الافتراضي «الرد على [name]».
  final String? title;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 6, 8, 0),
      padding: const EdgeInsetsDirectional.fromSTEB(10, 6, 4, 6),
      decoration: BoxDecoration(
        color: cs.onSurface.withAlpha(12),
        borderRadius: BorderRadius.circular(12),
        border: BorderDirectional(
          start: BorderSide(color: cs.primary, width: 3),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title ?? 'الرد على $name',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: cs.primary,
                        fontSize: 12,
                        fontWeight: FontWeight.w800)),
                Text(text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: context.muted, fontSize: 13)),
              ],
            ),
          ),
          IconButton(
            onPressed: onClose,
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.close_rounded, size: 20, color: context.muted),
          ),
        ],
      ),
    );
  }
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
    this.focusNode,
  });

  final TextEditingController controller;
  final FocusNode? focusNode;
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
                  focusNode: focusNode,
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
