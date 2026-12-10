import 'package:flutter/material.dart';
import 'dart:ui' as ui;

import 'package:audioplayers/audioplayers.dart';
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
    this.mediaUrl,
    this.mediaType,
    this.mediaSecs,
    this.reactions = const [],
    this.myReaction,
    this.onDoubleTap,
    this.onQuoteTap,
    this.highlight = false,
    this.whisper = false,
    this.whisperGone = false,
    this.whisperRevealed = false,
    this.mineBgOverride,
    this.otherBgOverride,
    this.otherFgOverride,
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

  /// صورة صاحب الرسالة بجانب الفقاعة (قطر 28): للطرفين.
  final Widget? avatar;

  /// يحجز مكان الصورة دون رسمها، ليبقى محاذاة الرسائل المتتالية واحدة.
  final bool reserveAvatar;

  final ChatQuote? quote;
  final ChatReadState readState;
  final VoidCallback? onReply;

  /// الرسالة عُدِّلت: تظهر كلمة «معدّلة» قبل الوقت.
  final bool edited;

  /// مرفق: صورة ('image') أو رسالة صوتية ('audio').
  final String? mediaUrl;
  final String? mediaType;
  final int? mediaSecs;

  /// تفاعلات الرسالة (معرّفات heart/laugh/...) وتفاعلي أنا.
  final List<String> reactions;
  final String? myReaction;
  final VoidCallback? onDoubleTap;

  /// الضغط على الاقتباس يقفز للرسالة الأصلية؛ highlight يومض بها.
  final VoidCallback? onQuoteTap;
  final bool highlight;

  /// رسالة همس: مموّهة عند المستلم حتى يضغط مطوّلاً، وتختفي بعد القراءة.
  final bool whisper, whisperGone, whisperRevealed;

  /// ألوان ثيم المحادثة (null = بحسب الاستوديو).
  final Color? mineBgOverride, otherBgOverride, otherFgOverride;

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

        final mineBg = mineBgOverride ?? cfg.modeColor('chMineBg', b, cs.primary);
        final mineFg = mineBgOverride != null
            ? readableOn(mineBg)
            : cfg.modeColor('chMineText', b,
                cfg.hasModeColor('chMineBg', dark)
                    ? readableOn(mineBg)
                    : cs.onPrimary);
        final otherBg = otherBgOverride ??
            cfg.modeColor('chOtherBg', b, cs.surfaceContainerHighest);
        final otherFg = otherFgOverride ??
            cfg.modeColor('chOtherText', b,
                cfg.hasModeColor('chOtherBg', dark)
                    ? readableOn(otherBg)
                    : cs.onSurface);
        final bg = mine ? mineBg : otherBg;
        final fg = mine ? mineFg : otherFg;
        final hasAvatarSlot = avatar != null || reserveAvatar;
        final w = (maxWidth ??
                MediaQuery.of(context).size.width * cfg.dbl('chMaxWidth')) -
            (hasAvatarSlot ? _avatarSlot : 0);
        final showTime = cfg.flag('chShowTime') && time != null;
        final showMeta =
            showTime || edited || readState != ChatReadState.none;

        // رموز تعبيرية فقط (حتى ٥): تُعرض كبيرة بلا فقاعة.
        final bigEmoji = !whisper && quote == null && mediaUrl == null &&
            _isEmojiOnly(text);
        final bodyFg = bigEmoji ? cs.onSurface : fg;
        final textStyle = TextStyle(
          color: fg,
          fontSize: bigEmoji ? 38 : cfg.dbl('chTextSize'),
          height: cfg.dbl('chLineHeight'),
        );
        final metaStyle = TextStyle(
            color: bodyFg.withAlpha(150), fontSize: cfg.dbl('chTimeSize'));

        Widget metaRow() => Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (edited) Text(showTime ? 'معدّلة · ' : 'معدّلة', style: metaStyle),
                if (showTime) Text(_hm(time!), style: metaStyle),
                if ((showTime || edited) && readState != ChatReadState.none)
                  const SizedBox(width: 4),
                _ticks(bigEmoji ? cs.surface : bg, bodyFg),
              ],
            );

        // الوقت في آخر الرسالة: مساحة خفية بعرضه تُحجز بعد آخر كلمة،
        // والوقت الظاهر يُرسم فوقها في الزاوية السفلية.
        final InlineSpan trailing = showMeta
            ? WidgetSpan(
                alignment: PlaceholderAlignment.bottom,
                child: Padding(
                  padding: const EdgeInsetsDirectional.only(start: 10),
                  child: Opacity(opacity: 0, child: metaRow()),
                ),
              )
            : const TextSpan();
        Widget bodyText(String t, {TextStyle? style}) =>
            Text.rich(TextSpan(text: t, style: style ?? textStyle, children: [trailing]));
        final hasTextBody = whisperGone || whisper || text.isNotEmpty;

        Widget bubble = Container(
          padding: bigEmoji
              ? const EdgeInsets.symmetric(horizontal: 4, vertical: 2)
              : EdgeInsets.symmetric(
                  horizontal: cfg.dbl('chPadH'), vertical: cfg.dbl('chPadV')),
          constraints: BoxConstraints(maxWidth: w),
          decoration: BoxDecoration(
            color: bigEmoji ? Colors.transparent : bg,
            borderRadius: BorderRadius.circular(cfg.dbl('chBubbleRadius')),
            border: highlight
                ? Border.all(color: bodyFg.withAlpha(190), width: 2)
                : null,
          ),
          child: Stack(
            children: [
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (quote != null)
                    _QuoteBlock(quote: quote!, fg: fg, onTap: onQuoteTap),
                  if (whisperGone)
                    bodyText('اختفت الرسالة بعد قراءتها',
                        style: TextStyle(
                            color: fg.withAlpha(170),
                            fontStyle: FontStyle.italic,
                            fontSize: cfg.dbl('chTextSize') - 1))
                  else if (whisper) ...[
                    Text(
                      mine
                          ? 'رسالة همس'
                          : (whisperRevealed
                              ? 'رسالة همس · اترك ليختفي'
                              : 'رسالة همس · اضغط مطوّلاً لقراءتها'),
                      style: TextStyle(color: fg.withAlpha(170), fontSize: 11),
                    ),
                    const SizedBox(height: 2),
                    if (!mine && !whisperRevealed)
                      ImageFiltered(
                        imageFilter: ui.ImageFilter.blur(sigmaX: 6, sigmaY: 6),
                        child: bodyText(text),
                      )
                    else
                      bodyText(text),
                  ],
                  if (!whisper && mediaUrl != null && mediaType == 'image')
                    Padding(
                      padding: EdgeInsets.only(bottom: text.isEmpty ? 0 : 6),
                      child: ChatImage(url: mediaUrl!),
                    ),
                  if (!whisper && mediaUrl != null && mediaType == 'audio')
                    VoiceBubble(url: mediaUrl!, secs: mediaSecs, fg: fg),
                  if (!whisper && text.isNotEmpty) bodyText(text),
                  if (!hasTextBody && showMeta) const SizedBox(height: 16),
                ],
              ),
              if (showMeta)
                PositionedDirectional(end: 0, bottom: 0, child: metaRow()),
            ],
          ),
        );

        if (bubbleKey != null) {
          bubble = RepaintBoundary(key: bubbleKey, child: bubble);
        }
        if (onLongPressStart != null || onDoubleTap != null) {
          bubble = GestureDetector(
            behavior: HitTestBehavior.opaque,
            onDoubleTap: onDoubleTap,
            onLongPressStart: onLongPressStart,
            onLongPressMoveUpdate: onLongPressMoveUpdate,
            onLongPressEnd: onLongPressEnd,
            onLongPressCancel: onLongPressCancel,
            child: bubble,
          );
        }
        bubble = Padding(
          padding: EdgeInsets.symmetric(vertical: cfg.dbl('chBubbleGap')),
          child: reactions.isEmpty
              ? bubble
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment:
                      mine ? CrossAxisAlignment.start : CrossAxisAlignment.end,
                  children: [
                    bubble,
                    Transform.translate(
                      offset: const Offset(0, -6),
                      child: _ReactionPill(
                          reactions: reactions, mine: myReaction != null),
                    ),
                  ],
                ),
        );

        final avatarSlot = SizedBox(
          width: _avatarSlot,
          child: avatar == null
              ? null
              : Padding(
                  // الصورة على الجهة الخارجية: فراغ بينها وبين الفقاعة.
                  padding: mine
                      ? const EdgeInsetsDirectional.only(end: 6)
                      : const EdgeInsetsDirectional.only(start: 6),
                  child: avatar,
                ),
        );

        Widget row = Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (mine && hasAvatarSlot) avatarSlot,
            bubble,
            if (!mine && hasAvatarSlot) avatarSlot,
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

/// أيقونات التفاعلات تحت الفقاعة.
class _ReactionPill extends StatelessWidget {
  const _ReactionPill({required this.reactions, required this.mine});

  final List<String> reactions;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    final kinds = <String>{...reactions}.take(3).toList();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
            color: mine ? cs.primary : cs.outlineVariant, width: mine ? 1.5 : 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final k in kinds)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 2),
              child: Image.asset('assets/reactions/$k.png',
                  width: 15, height: 15,
                  errorBuilder: (_, __, ___) => const SizedBox(width: 15)),
            ),
          if (reactions.length > 1)
            Text(toArabicDigits('${reactions.length}'),
                style: TextStyle(fontSize: 11, color: cs.onSurface)),
        ],
      ),
    );
  }
}

/// هل النص رموز تعبيرية فقط (حتى ٥)؟ فتُعرض كبيرة.
bool _isEmojiOnly(String t) {
  final s = t.trim();
  if (s.isEmpty) return false;
  var n = 0;
  for (final r in s.runes) {
    if (r == 0x200D || r == 0xFE0F || r == 0x20E3 || r == 0x20) continue;
    if (r >= 0x1F3FB && r <= 0x1F3FF) continue;
    final e = (r >= 0x1F300 && r <= 0x1FAFF) ||
        (r >= 0x1F000 && r <= 0x1F2FF) ||
        (r >= 0x2600 && r <= 0x27BF) ||
        (r >= 0x2B00 && r <= 0x2BFF) ||
        r == 0x3030 || r == 0x303D;
    if (!e) return false;
    n++;
  }
  return n > 0 && n <= 5;
}

class _QuoteBlock extends StatelessWidget {
  const _QuoteBlock({required this.quote, required this.fg, this.onTap});

  final ChatQuote quote;
  final Color fg;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: _body(),
      );

  Widget _body() => Container(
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
    this.onPickImage,
    this.onStartRecord,
    this.recording = false,
    this.recordSecs = 0,
    this.onCancelRecord,
    this.onSendRecord,
    this.whisper = false,
    this.onToggleWhisper,
    this.accent,
  });

  final TextEditingController controller;
  final FocusNode? focusNode;
  final VoidCallback onSend;
  final ValueChanged<String>? onChanged;
  final bool sending, enabled;

  /// إرسال صورة (null = الزر مخفي، كما في معاينة الاستوديو).
  final VoidCallback? onPickImage;

  /// بدء تسجيل صوتي (null = الزر مخفي).
  final VoidCallback? onStartRecord;
  final bool recording;
  final int recordSecs;
  final VoidCallback? onCancelRecord;
  final VoidCallback? onSendRecord;

  /// وضع الهمس (null = الزر مخفي) ولون الثيم.
  final bool whisper;
  final VoidCallback? onToggleWhisper;
  final Color? accent;

  static String _mmss(int s) {
    final m = (s ~/ 60).toString().padLeft(2, '0');
    final r = (s % 60).toString().padLeft(2, '0');
    return toArabicDigits('$m:$r');
  }

  @override
  Widget build(BuildContext context) => StudioBuilder(builder: (context, cfg) {
        final cs = context.colors;
        final b = Theme.of(context).brightness;
        final fill = cfg.modeColor('chInputBg', b, cs.onSurface.withAlpha(12));
        final sendColor =
            accent ?? cfg.modeColor('chSendIconColor', b, cs.primary);

        if (recording) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'إلغاء التسجيل',
                  onPressed: onCancelRecord,
                  icon: const Icon(Icons.delete_outline_rounded),
                  color: cs.error,
                ),
                Expanded(
                  child: Container(
                    height: 48,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: fill,
                      borderRadius:
                          BorderRadius.circular(cfg.dbl('chInputRadius')),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.fiber_manual_record_rounded,
                            size: 14, color: cs.error),
                        const SizedBox(width: 8),
                        Text('جارٍ التسجيل  ${_mmss(recordSecs)}'),
                      ],
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'إرسال',
                  onPressed: onSendRecord,
                  icon: Icon(Icons.send_rounded,
                      size: cfg.dbl('chSendIconSize')),
                  color: sendColor,
                ),
              ],
            ),
          );
        }

        return Padding(
          padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
          child: Row(
            children: [
              if (onPickImage != null)
                IconButton(
                  tooltip: 'إرسال صورة',
                  onPressed: sending || !enabled ? null : onPickImage,
                  icon: const Icon(Icons.image_outlined),
                  color: sendColor,
                ),
              Expanded(
                child: TextField(
                  controller: controller,
                  focusNode: focusNode,
                  onChanged: onChanged,
                  enabled: enabled,
                  maxLength: cfg.dbl('chMaxLength').round(),
                  decoration: InputDecoration(
                    hintText: whisper ? 'اكتب رسالة همس' : cfg.str('chInputHint'),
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
              if (onToggleWhisper != null)
                IconButton(
                  tooltip: whisper ? 'إلغاء وضع الهمس' : 'رسالة همس',
                  onPressed: onToggleWhisper,
                  icon: Icon(whisper
                      ? Icons.visibility_off_rounded
                      : Icons.visibility_off_outlined),
                  color: whisper ? sendColor : cs.onSurface.withAlpha(140),
                  style: whisper
                      ? IconButton.styleFrom(
                          backgroundColor: sendColor.withAlpha(30))
                      : null,
                ),
              if (onStartRecord != null)
                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: controller,
                  builder: (_, v, __) => v.text.trim().isNotEmpty
                      ? const SizedBox.shrink()
                      : IconButton(
                          tooltip: 'تسجيل صوت',
                          onPressed: sending || !enabled ? null : onStartRecord,
                          icon: const Icon(Icons.mic_none_rounded),
                          color: sendColor,
                        ),
                ),
              FlyingSendButton(
                controller: controller,
                onPressed: sending || !enabled ? null : onSend,
                color: sendColor,
                size: cfg.dbl('chSendIconSize'),
              ),
            ],
          ),
        );
      });
}

/// صورة داخل فقاعة؛ الضغط يفتحها بحجم كامل.
class ChatImage extends StatelessWidget {
  const ChatImage({super.key, required this.url});

  final String url;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute(
            builder: (_) => Scaffold(
              backgroundColor: Colors.black,
              appBar: AppBar(
                backgroundColor: Colors.black,
                foregroundColor: Colors.white,
              ),
              body: Center(
                child: InteractiveViewer(child: Image.network(url)),
              ),
            ),
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 230, maxHeight: 280),
            child: Image.network(
              url,
              fit: BoxFit.cover,
              loadingBuilder: (_, child, p) => p == null
                  ? child
                  : const SizedBox(
                      width: 160,
                      height: 160,
                      child: Center(child: CircularProgressIndicator())),
              errorBuilder: (_, __, ___) => const SizedBox(
                  width: 160,
                  height: 100,
                  child: Center(child: Icon(Icons.broken_image_outlined))),
            ),
          ),
        ),
      );
}

/// مشغّل رسالة صوتية: تشغيل/إيقاف وشريط تقدّم ومدة.
class VoiceBubble extends StatefulWidget {
  const VoiceBubble({super.key, required this.url, this.secs, required this.fg});

  final String url;
  final int? secs;
  final Color fg;

  @override
  State<VoiceBubble> createState() => _VoiceBubbleState();
}

class _VoiceBubbleState extends State<VoiceBubble> {
  static const _bars = 20;
  AudioPlayer? _p;
  bool _playing = false;
  Duration _pos = Duration.zero;
  Duration? _dur;
  double _rate = 1;

  @override
  void dispose() {
    _p?.dispose();
    super.dispose();
  }

  AudioPlayer _player() {
    final p = AudioPlayer();
    p.onPlayerStateChanged.listen((s) {
      if (mounted) setState(() => _playing = s == PlayerState.playing);
    });
    p.onPositionChanged.listen((d) {
      if (mounted) setState(() => _pos = d);
    });
    p.onDurationChanged.listen((d) {
      if (mounted) setState(() => _dur = d);
    });
    p.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _pos = Duration.zero);
    });
    return p;
  }

  Future<void> _toggle() async {
    try {
      final p = _p ??= _player();
      if (_playing) {
        await p.pause();
      } else if (_pos > Duration.zero) {
        await p.resume();
      } else {
        await p.play(UrlSource(widget.url));
        await p.setPlaybackRate(_rate);
      }
    } catch (_) {}
  }

  Future<void> _cycleRate() async {
    final next = _rate == 1 ? 1.5 : (_rate == 1.5 ? 2.0 : 1.0);
    setState(() => _rate = next);
    try {
      await _p?.setPlaybackRate(next);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final total = _dur?.inMilliseconds ??
        ((widget.secs ?? 0) * 1000);
    final progress =
        total <= 0 ? 0.0 : (_pos.inMilliseconds / total).clamp(0.0, 1.0);
    final shown = _playing || _pos > Duration.zero
        ? _pos.inSeconds
        : (widget.secs ?? _dur?.inSeconds ?? 0);
    return SizedBox(
      width: 232,
      child: Row(
        children: [
          InkWell(
            onTap: _toggle,
            customBorder: const CircleBorder(),
            child: Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                  shape: BoxShape.circle, color: widget.fg.withAlpha(40)),
              child: Icon(
                  _playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  color: widget.fg),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: SizedBox(
              height: 26,
              child: Row(
                children: [
                  for (var i = 0; i < _bars; i++)
                    Expanded(
                      child: Center(
                        child: Container(
                          height: 6.0 + ((widget.url.hashCode.abs() + i * 37) * (i + 3)) % 18,
                          margin: const EdgeInsets.symmetric(horizontal: 1),
                          decoration: BoxDecoration(
                            color: widget.fg
                                .withAlpha(i / _bars < progress ? 255 : 85),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(ChatInputBar._mmss(shown),
              style: TextStyle(color: widget.fg.withAlpha(200), fontSize: 12)),
          const SizedBox(width: 6),
          InkWell(
            onTap: _cycleRate,
            borderRadius: BorderRadius.circular(8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: widget.fg.withAlpha(36),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                  toArabicDigits(
                      _rate == 1 ? '1×' : (_rate == 1.5 ? '1.5×' : '2×')),
                  style: TextStyle(color: widget.fg, fontSize: 11)),
            ),
          ),
        ],
      ),
    );
  }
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
