import '../../../core/widgets/loading_badge.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/services.dart';

import '../../../app_studio.dart';
import '../../../core/services/voice_cache.dart';
import '../../../core/theme/theme_x.dart';
import '../../../core/utils/arabic_numbers.dart';
import '../../../core/widgets/drop.dart' show TypingDrops;
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../data/models/conversation.dart';
import 'link_preview.dart';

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
/// sending = قيد الإرسال (مؤشر تحميل)، failed = فشل (اضغط لإعادة المحاولة).
enum ChatReadState { none, sending, failed, sent, read }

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
    this.metaVisible = false,
    this.onTap,
    this.localImage,
    this.localAudio,
    this.pending = false,
    this.onRetry,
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
    this.expiresAt,
    this.pinned = false,
    this.animateIn = false,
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

  /// ضغطة واحدة تُظهر الوقت أسفل الرسالة (يتحكم بها chat_screen).
  final bool metaVisible;
  final VoidCallback? onTap;

  /// صورة محلية أثناء الرفع، وحالة الإرسال، وإعادة المحاولة عند الفشل.
  final Uint8List? localImage;

  /// تسجيل صوتي محلي أثناء الرفع (يُسمع فوراً).
  final Uint8List? localAudio;
  final bool pending;
  final VoidCallback? onRetry;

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

  /// رسالة مؤقتة / مثبّتة، وتشغيل حركة الدخول.
  final DateTime? expiresAt;
  final bool pinned, animateIn;

  static const double _avatarSlot = 28 + 6;

  static String _hm(DateTime t) {
    final h = t.hour.toString().padLeft(2, '0');
    final m = t.minute.toString().padLeft(2, '0');
    return toArabicDigits('$h:$m');
  }

  Widget _ticks(Color bg, Color fg) {
    if (readState == ChatReadState.none) return const SizedBox.shrink();
    final Widget icon;
    if (readState == ChatReadState.sending) {
      icon = SizedBox(
        key: const ValueKey('t-sending'),
        width: 12,
        height: 12,
        child: CircularProgressIndicator(
            strokeWidth: 1.6, color: fg.withAlpha(190)),
      );
    } else if (readState == ChatReadState.failed) {
      icon = const Icon(Icons.error_outline_rounded,
          key: ValueKey('t-failed'), size: 15, color: Color(0xFFE53935));
    } else {
      final read = readState == ChatReadState.read;
      final readColor = bg.computeLuminance() < 0.6
          ? const Color(0xFF4FC3F7)
          : const Color(0xFF1976D2);
      icon = Icon(
        read ? Icons.done_all_rounded : Icons.done_rounded,
        key: ValueKey(read ? 't-read' : 't-sent'),
        size: 15,
        color: read ? readColor : fg.withAlpha(150),
      );
    }
    // كل حالة تدخل بقفزة تكبير سريعة، والخروج بتلاشٍ؛ والحجم ثابت فلا يقفز النص.
    return SizedBox(
      width: 15,
      height: 15,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 320),
        switchInCurve: Curves.elasticOut,
        switchOutCurve: Curves.easeIn,
        transitionBuilder: (child, a) => FadeTransition(
          opacity: a.drive(CurveTween(curve: const Interval(0, 0.5))),
          child: ScaleTransition(scale: a, child: child),
        ),
        child: Center(key: icon.key, child: icon),
      ),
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
        // الوقت مخفي افتراضياً ويظهر أسفل الرسالة بضغطة واحدة (metaVisible).
        // داخل الفقاعة مؤشر الإرسال والقراءة.
        final showTime = time != null;
        // الصحّان داخل الفقاعة في آخر الرسالة، والوقت أسفلها عند الضغط.
        final showMeta = mine && readState != ChatReadState.none;

        // رموز تعبيرية فقط (حتى ٥): تُعرض كبيرة بلا فقاعة.
        final bigEmoji = !whisper && quote == null && mediaType == null &&
            _isEmojiOnly(text);
        final bodyFg = bigEmoji ? cs.onSurface : fg;
        final textStyle = TextStyle(
          color: fg,
          fontSize: bigEmoji ? 38 : cfg.dbl('chTextSize'),
          height: cfg.dbl('chLineHeight'),
        );
        final metaStyle = TextStyle(
            color: bodyFg.withAlpha(150), fontSize: cfg.dbl('chTimeSize'));

        Widget metaRow({bool full = false, bool ticks = true}) => Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (full && edited)
                  Text(showTime ? 'معدّلة · ' : 'معدّلة', style: metaStyle),
                if (full && showTime) Text(_hm(time!), style: metaStyle),
                if (full &&
                    ticks &&
                    (showTime || edited) &&
                    readState != ChatReadState.none)
                  const SizedBox(width: 4),
                if (ticks) _ticks(bigEmoji ? cs.surface : bg, bodyFg),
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
        final hasTextBody = whisperGone || text.isNotEmpty;
        final hasImage = !whisperGone &&
            mediaType == 'image' &&
            (mediaUrl != null || localImage != null);
        final hasAudio = !whisperGone &&
            mediaType == 'audio' &&
            (mediaUrl != null || pending || localAudio != null);
        // وقت الرسالة الصوتية في آخر نفس السطر فلا يزيد الحشو السفلي.
        final audioInline = hasAudio && text.isEmpty;
        final hideWhisper = whisper && !mine && !whisperRevealed;
        final firstUrl = !whisper ? firstUrlIn(text) : null;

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
                  if (pinned || expiresAt != null)
                    _TagsRow(fg: fg, pinned: pinned, expiresAt: expiresAt),
                  if (whisperGone)
                    bodyText('اختفت الرسالة بعد قراءتها',
                        style: TextStyle(
                            color: fg.withAlpha(170),
                            fontStyle: FontStyle.italic,
                            fontSize: cfg.dbl('chTextSize') - 1))
                  else ...[
                    if (whisper)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 2),
                        child: Text(
                          mine
                              ? 'رسالة همس'
                              : (whisperRevealed
                                  ? 'رسالة همس · اترك ليختفي'
                                  : 'رسالة همس · اضغط مطوّلاً لعرضها'),
                          style: TextStyle(
                              color: fg.withAlpha(170), fontSize: 11),
                        ),
                      ),
                    if (hasImage)
                      Padding(
                        padding: EdgeInsets.only(bottom: text.isEmpty ? 0 : 6),
                        child: hideWhisper
                            ? ImageFiltered(
                                imageFilter:
                                    ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                                child: ChatImage(
                                    url: mediaUrl ?? '', tappable: false),
                              )
                            : ChatImage(
                                url: mediaUrl ?? '',
                                bytes: localImage,
                                loading: pending,
                                tappable: !whisper && !pending,
                              ),
                      ),
                    if (hasAudio)
                      hideWhisper
                          ? LockedVoice(
                              secs: mediaSecs, fg: fg, trailing: showMeta ? metaRow() : null)
                          : VoiceBubble(
                              url: mediaUrl ?? '',
                              secs: mediaSecs,
                              fg: fg,
                              pending: pending,
                              localBytes: localAudio,
                              autoPlay: whisper && !mine,
                              trailing: showMeta ? metaRow() : null,
                            ),
                    if (text.isNotEmpty)
                      (whisper && !mine && !whisperRevealed)
                          ? ImageFiltered(
                              imageFilter:
                                  ui.ImageFilter.blur(sigmaX: 6, sigmaY: 6),
                              child: bodyText(text),
                            )
                          : bodyText(text),
                    if (firstUrl != null)
                      LinkPreviewCard(url: firstUrl, fg: fg),
                  ],
                  if (!hasTextBody && !audioInline && showMeta)
                    const SizedBox(height: 16),
                ],
              ),
              if (showMeta && !audioInline)
                PositionedDirectional(
                    end: 0,
                    bottom: 0,
                    child: metaRow()),
            ],
          ),
        );

        if (bubbleKey != null) {
          bubble = RepaintBoundary(key: bubbleKey, child: bubble);
        }
        if (onLongPressStart != null ||
            onDoubleTap != null ||
            onTap != null ||
            readState == ChatReadState.failed) {
          bubble = GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: readState == ChatReadState.failed ? onRetry : onTap,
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
          child: (reactions.isEmpty && !metaVisible)
              ? bubble
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment:
                      mine ? CrossAxisAlignment.start : CrossAxisAlignment.end,
                  children: [
                    bubble,
                    if (reactions.isNotEmpty)
                      Transform.translate(
                        offset: const Offset(0, -6),
                        child: _ReactionPill(
                            reactions: reactions, mine: myReaction != null),
                      ),
                    if (metaVisible)
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: onTap,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(6, 2, 6, 0),
                          child: metaRow(full: true, ticks: false),
                        ),
                      ),
                  ],
                ),
        );

        // موضع الصورة المصغّرة: أعلى عند التفاعل أو الرد أو صورة مع نص،
        // والمنتصف في كل ما عدا ذلك (لا يوجد أسفل).
        final avatarTop = reactions.isNotEmpty ||
            quote != null ||
            (hasImage && text.isNotEmpty);
        final avatarAlign =
            avatarTop ? Alignment.topCenter : Alignment.center;
        final avatarSlot = SizedBox(
          width: _avatarSlot,
          child: avatar == null
              ? null
              : Padding(
                  // الصورة على الجهة الخارجية: فراغ بينها وبين الفقاعة.
                  padding: mine
                      ? const EdgeInsetsDirectional.only(end: 6)
                      : const EdgeInsetsDirectional.only(start: 6),
                  child: Align(
                      alignment: avatarAlign,
                      widthFactor: 1,
                      child: Padding(
                          padding: EdgeInsets.only(
                              top: avatarTop ? cfg.dbl('chBubbleGap') : 0),
                          child: avatar)),
                ),
        );

        Widget row = IntrinsicHeight(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (mine && hasAvatarSlot) avatarSlot,
              Align(alignment: Alignment.bottomCenter, child: bubble),
              if (!mine && hasAvatarSlot) avatarSlot,
            ],
          ),
        );

        if (onReply != null) {
          row = SwipeToReply(
            // رسائل الطرف الآخر نحو اليمين، ورسائلي نحو اليسار (اتجاه فعلي).
            toRight: !mine,
            onReply: onReply!,
            child: row,
          );
        }

        if (animateIn) {
          row = TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 340),
            curve: Curves.easeOutBack,
            builder: (ctx, v, child) => Opacity(
              opacity: v.clamp(0.0, 1.0).toDouble(),
              child: Transform.translate(
                // ينزلق من جهة المرسل: رسائلي من جهتي، والطرف الآخر من جهته.
                offset: Offset(
                    (1 - v) *
                        28 *
                        ((mine ^ (Directionality.of(ctx) == TextDirection.rtl))
                            ? 1.0
                            : -1.0),
                    (1 - v) * 14),
                child: Transform.scale(
                    scale: 0.88 + 0.12 * v,
                    alignment:
                        mine ? Alignment.bottomRight : Alignment.bottomLeft,
                    child: child),
              ),
            ),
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

/// وسوم صغيرة أعلى الفقاعة: تثبيت، رسالة مؤقتة.
class _TagsRow extends StatelessWidget {
  const _TagsRow(
      {required this.fg, required this.pinned, this.expiresAt});

  final Color fg;
  final bool pinned;
  final DateTime? expiresAt;

  static String left(Duration d) {
    if (d.inDays >= 1) return toArabicDigits('${d.inDays} يوم');
    if (d.inHours >= 1) return toArabicDigits('${d.inHours} س');
    return toArabicDigits('${math.max(1, d.inMinutes)} د');
  }

  @override
  Widget build(BuildContext context) {
    final st = TextStyle(color: fg.withAlpha(185), fontSize: 11);
    Widget tag(IconData i, String t) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(i, size: 12, color: fg.withAlpha(185)),
            const SizedBox(width: 3),
            Text(t, style: st),
          ],
        );
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Wrap(
        spacing: 8,
        runSpacing: 2,
        children: [
          if (pinned) tag(Icons.push_pin_rounded, 'مثبّتة'),
          if (expiresAt != null)
            tag(Icons.timer_outlined,
                'تختفي بعد ${left(expiresAt!.difference(DateTime.now()))}'),
        ],
      ),
    );
  }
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
    var delta = widget.toRight ? d.delta.dx : -d.delta.dx;
    // مقاومة مطاطية بعد بلوغ حد التفعيل.
    if (_dx >= _trigger && delta > 0) delta *= 0.35;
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
    if (fire) HapticFeedback.lightImpact();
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
                child: AnimatedScale(
                  // قفزة عند بلوغ حد التفعيل.
                  scale: (0.6 + 0.4 * progress) * (_fired ? 1.25 : 1.0),
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutBack,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: cs.primary.withAlpha(_fired ? 80 : 30),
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
                _dragging ? Duration.zero : const Duration(milliseconds: 380),
            curve: Curves.elasticOut,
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
    this.recordLevel,
    this.onCancelRecord,
    this.onSendRecord,
    this.holding = false,
    this.onMicTap,
    this.editing = false,
    this.onHoldEnd,
    this.onLockRecord,
    this.whisper = false,
    this.onToggleWhisper,
    this.accent,
    this.onOptions,
    this.optionsActive = false,
  });

  /// خيارات الإرسال (مؤقتة، ردود سريعة) ومؤشر تفعيلها.
  final VoidCallback? onOptions;
  final bool optionsActive;

  final TextEditingController controller;
  final FocusNode? focusNode;
  final VoidCallback onSend;
  final ValueChanged<String>? onChanged;
  final bool sending, enabled;

  /// إرسال صورة (null = الزر مخفي، كما في معاينة الاستوديو).
  final VoidCallback? onPickImage;

  /// التسجيل جارٍ بالضغط المطوّل (رفع الإصبع يرسل).
  final bool holding;
  final VoidCallback? onMicTap;

  /// أثناء تعديل رسالة يبقى زر الإرسال ظاهراً حتى لو فرغ الحقل.
  final bool editing;

  /// انتهاء الضغط: true يرسل، false يلغي.
  final ValueChanged<bool>? onHoldEnd;

  /// السحب للأعلى يقفل التسجيل.
  final VoidCallback? onLockRecord;

  /// بدء تسجيل صوتي (null = الزر مخفي).
  final VoidCallback? onStartRecord;
  final bool recording;
  final int recordSecs;

  /// مستوى الصوت الحي (0..1) لرسم موجة التسجيل.
  final ValueListenable<double>? recordLevel;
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

        // تسجيل بلا ضغط (من «رد بصوت»): أزرار حذف وإرسال.
        if (recording && !holding) {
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
                        Text(_mmss(recordSecs)),
                        const SizedBox(width: 10),
                        if (recordLevel != null)
                          Expanded(
                              child: _RecLevels(
                                  level: recordLevel!, color: cs.error))
                        else
                          const Text('جارٍ التسجيل'),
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

        final held = recording && holding;

        // يبقى المايك في نفس مكانه من الشجرة أثناء التسجيل (بمفتاح ثابت)
        // كي لا تضيع الضغطة عند تبدّل الشريط.
        Widget mic() => Listener(
              onPointerCancel: (_) {
                onHoldEnd?.call(false);
              },
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onMicTap,
                onLongPressStart:
                    sending || !enabled ? null : (_) => onStartRecord?.call(),
                // السحب يميناً يلغي، وللأعلى يقفل.
                onLongPressMoveUpdate: (d) {
                  final dx = d.offsetFromOrigin.dx;
                  final up = -d.offsetFromOrigin.dy;
                  if (up > 70 && up > dx) {
                    onLockRecord?.call();
                  } else if (dx > 80) {
                    onHoldEnd?.call(false);
                  }
                },
                onLongPressEnd: (_) => onHoldEnd?.call(true),
                child: Semantics(
                  button: true,
                  label: 'تسجيل صوت (اضغط مطوّلاً)',
                  child: SizedBox(
                    width: 48,
                    height: 48,
                    child: Stack(
                      clipBehavior: Clip.none,
                      alignment: Alignment.center,
                      children: [
                        // هالة نابضة خلف المايك تتفاعل مع موجات الصوت.
                        if (held)
                          Positioned.fill(
                            child: IgnorePointer(
                              child: _MicPulse(
                                  level: recordLevel, color: cs.error),
                            ),
                          ),
                        AnimatedScale(
                          scale: held ? 1.35 : 1,
                          duration: const Duration(milliseconds: 160),
                          child: Icon(
                              held ? Icons.mic_rounded : Icons.mic_none_rounded,
                              color: held ? cs.error : sendColor),
                        ),
                        // مؤشر القفل فوق المايك أثناء الضغط.
                        if (held)
                          Positioned(
                            bottom: 56,
                            child: IgnorePointer(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 6, vertical: 10),
                                decoration: BoxDecoration(
                                  color: cs.surface,
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                      color: cs.onSurface.withAlpha(40)),
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.lock_outline_rounded,
                                        size: 18,
                                        color: cs.onSurface.withAlpha(170)),
                                    const SizedBox(height: 4),
                                    Icon(Icons.keyboard_arrow_up_rounded,
                                        size: 18,
                                        color: cs.onSurface.withAlpha(170)),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            );

        final row = Padding(
          key: const ValueKey('row'),
          padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
          child: Row(
            children: [
              if (held)
                Expanded(
                  key: const ValueKey('rec'),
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
                        Text(_mmss(recordSecs)),
                        const SizedBox(width: 10),
                        Expanded(
                            child: recordLevel != null
                                ? _RecLevels(
                                    level: recordLevel!, color: cs.error)
                                : const SizedBox.shrink()),
                        const SizedBox(width: 10),
                        _SlideToCancelHint(
                            color: cs.onSurface.withAlpha(150)),
                      ],
                    ),
                  ),
                )
              else ...[
                if (onOptions != null)
                  IconButton(
                    tooltip: 'خيارات الإرسال',
                    onPressed: sending || !enabled ? null : onOptions,
                    icon: Badge(
                      isLabelVisible: optionsActive,
                      smallSize: 8,
                      child: const Icon(Icons.add_circle_outline_rounded),
                    ),
                    color: sendColor,
                  ),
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
              ],
              // زر واحد: مايك والحقل فارغ، وإرسال عند الكتابة أو التعديل.
              // ضغطة مطوّلة على الإرسال أو شارة العين تشغّل الهمس.
              Stack(
                key: const ValueKey('action'),
                clipBehavior: Clip.none,
                children: [
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: controller,
                    builder: (_, v, __) {
                      final showSend = !held &&
                          (onStartRecord == null ||
                              editing ||
                              v.text.trim().isNotEmpty);
                      return AnimatedSwitcher(
                        duration: const Duration(milliseconds: 280),
                        transitionBuilder: (child, a) => FadeTransition(
                          opacity: a,
                          child: ScaleTransition(scale: a, child: child),
                        ),
                        child: showSend
                            ? GestureDetector(
                                key: const ValueKey('send'),
                                onLongPress: onToggleWhisper == null
                                    ? null
                                    : () {
                                        HapticFeedback.mediumImpact();
                                        onToggleWhisper!();
                                      },
                                child: FlyingSendButton(
                                  controller: controller,
                                  onPressed:
                                      sending || !enabled ? null : onSend,
                                  color: sendColor,
                                  size: cfg.dbl('chSendIconSize'),
                                ),
                              )
                            : KeyedSubtree(
                                key: const ValueKey('mic'), child: mic()),
                      );
                    },
                  ),
                  if (onToggleWhisper != null && !held)
                    PositionedDirectional(
                      top: 0,
                      start: 0,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: onToggleWhisper,
                        child: Padding(
                          padding: const EdgeInsets.all(5),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            width: 17,
                            height: 17,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: whisper ? sendColor : cs.surface,
                              border: Border.all(
                                  color: whisper
                                      ? sendColor
                                      : cs.onSurface.withAlpha(90),
                                  width: 1),
                            ),
                            child: Icon(
                              Icons.visibility_off_rounded,
                              size: 11,
                              color: whisper
                                  ? readableOn(sendColor)
                                  : cs.onSurface.withAlpha(150),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        );
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (whisper && !held)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              child: Row(
                children: [
                  Icon(Icons.visibility_off_rounded, size: 14, color: sendColor),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'وضع الهمس: ما ترسله (نص أو صورة أو صوت) يختفي بعد قراءته',
                      style: TextStyle(
                          fontSize: 12, color: cs.onSurface.withAlpha(170)),
                    ),
                  ),
                ],
              ),
            ),
            row,
          ],
        );
      });
}

/// «مرّر للإلغاء» مع سهم صغير ينزلق بسلاسة نحو اليمين ويتلاشى ثم يعود.
class _SlideToCancelHint extends StatefulWidget {
  const _SlideToCancelHint({required this.color});

  final Color color;

  @override
  State<_SlideToCancelHint> createState() => _SlideToCancelHintState();
}

class _SlideToCancelHintState extends State<_SlideToCancelHint>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1100))
    ..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        // ترتيب ثابت: النص ثم السهم على يمينه.
        textDirection: TextDirection.ltr,
        children: [
          Text('مرّر للإلغاء',
              textDirection: TextDirection.rtl,
              style: TextStyle(fontSize: 12, color: widget.color)),
          const SizedBox(width: 2),
          AnimatedBuilder(
            animation: _c,
            builder: (_, child) {
              final t = Curves.easeInOut.transform(_c.value);
              // يظهر ويختفي تدريجياً عند الطرفين فلا يقفز عند الإعادة.
              final fade = (1 - (2 * _c.value - 1).abs()).clamp(0.0, 1.0);
              return Opacity(
                opacity: fade,
                child: Transform.translate(
                    offset: Offset(8 * t, 0), child: child),
              );
            },
            child: Icon(Icons.arrow_forward_rounded,
                size: 14,
                color: widget.color,
                textDirection: TextDirection.ltr),
          ),
          const SizedBox(width: 8),
        ],
      );
}

/// صورة داخل فقاعة؛ الضغط يفتحها بحجم كامل.
class ChatImage extends StatelessWidget {
  const ChatImage({
    super.key,
    required this.url,
    this.bytes,
    this.loading = false,
    this.tappable = true,
  });

  final String url;

  /// صورة محلية أثناء الرفع (تُعرض فوراً قبل أن تصل للخادم).
  final Uint8List? bytes;
  final bool loading, tappable;

  Widget _img({BoxFit? fit, double loadSize = 160}) => bytes != null
      ? Image.memory(bytes!, fit: fit)
      : Image(image: CachedNetworkImageProvider(url),
          fit: fit,
          loadingBuilder: (_, child, p) => p == null
              ? child
              : LoadingBox(width: loadSize, height: loadSize),
          errorBuilder: (_, __, ___) => const SizedBox(
              width: 160,
              height: 100,
              child: Center(child: Icon(Icons.broken_image_outlined))),
        );

  void _open(BuildContext context) =>
      Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute(
          builder: (_) => Scaffold(
            backgroundColor: Colors.black,
            appBar: AppBar(
              backgroundColor: Colors.black,
              foregroundColor: Colors.white,
            ),
            body: Center(child: InteractiveViewer(child: _img())),
          ),
        ),
      );

  // الضغط على الصورة يفتحها؛ والضغط أسفلها يُظهر الوقت (من الفقاعة).
  @override
  Widget build(BuildContext context) => StudioBuilder(builder: (context, cfg) {
        final maxW = cfg.dbl('chImgMaxW');
        final maxH = cfg.dbl('chImgMaxH');
        final minW = cfg.dbl('chImgMinW');
        final fixed = cfg.flag('chImgFixedSize');
        final contain = cfg.flag('chImgContain');
        final radius = cfg.dbl('chImgRadius');
        final border = cfg.dbl('chImgBorder');
        final pad = cfg.dbl('chImgPad');
        final fit = contain ? BoxFit.contain : BoxFit.cover;
        Widget img = ConstrainedBox(
          constraints: BoxConstraints(
              minWidth: minW, maxWidth: maxW, maxHeight: maxH),
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (fixed)
                SizedBox(
                    width: maxW,
                    height: maxH,
                    child: _img(fit: fit, loadSize: cfg.dbl('chImgLoadSize')))
              else
                _img(fit: fit, loadSize: cfg.dbl('chImgLoadSize')),
              if (loading)
                Positioned.fill(
                  child: Container(
                    color: Colors.black38,
                    child: const Center(
                      child: SizedBox(
                        width: 28,
                        height: 28,
                        child: CircularProgressIndicator(
                            strokeWidth: 3, color: Colors.white),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
        img = ClipRRect(borderRadius: BorderRadius.circular(radius), child: img);
        if (border > 0) {
          img = DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(radius + border),
              border: Border.all(
                  color: context.colors.onSurface.withAlpha(60), width: border),
            ),
            child: img,
          );
        }
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: tappable && !loading ? () => _open(context) : null,
          child: pad > 0 ? Padding(padding: EdgeInsets.all(pad), child: img) : img,
        );
      });
}

/// مشغّل رسالة صوتية: تشغيل/إيقاف، موجة تتقدّم بسلاسة (كل إطار)، وتقديم/إرجاع
/// يدوي لأي نقطة بالسحب أو الضغط على الموجة دون قفزات أو تقطيع.
class VoiceBubble extends StatefulWidget {
  const VoiceBubble({
    super.key,
    required this.url,
    this.secs,
    required this.fg,
    this.pending = false,
    this.autoPlay = false,
    this.trailing,
    this.localBytes,
  });

  final String url;
  final int? secs;
  final Color fg;

  /// قيد الرفع: مؤشر تحميل بدل زر التشغيل (إلا إن توفّر الصوت محلياً).
  final bool pending;

  /// يبدأ التشغيل فور ظهوره (همس يُسمع أثناء الضغط).
  final bool autoPlay;

  /// الوقت وعلامات القراءة في آخر السطر نفسه.
  final Widget? trailing;

  /// تسجيلي أنا قبل اكتمال الرفع: يمكن سماعه فوراً من الذاكرة.
  final Uint8List? localBytes;

  @override
  State<VoiceBubble> createState() => _VoiceBubbleState();
}

class _VoiceBubbleState extends State<VoiceBubble>
    with SingleTickerProviderStateMixin {
  static const _bars = 28;

  /// رسالة صوتية واحدة تعمل في كل وقت.
  static _VoiceBubbleState? _active;

  AudioPlayer? _p;
  Future<void>? _ready;
  final List<StreamSubscription<dynamic>> _subs = [];
  late final Ticker _ticker;

  /// الموضع الحالي للعرض (يُحدَّث كل إطار أثناء التشغيل) وموضع السحب (0..1).
  final ValueNotifier<Duration> _posN = ValueNotifier(Duration.zero);
  final ValueNotifier<double?> _drag = ValueNotifier(null);

  bool _playing = false;
  bool _loading = false;
  Duration? _dur;
  double _rate = 1;

  // استيفاء الموضع بين تحديثات المشغّل: موضع معروف + الزمن المنقضي منذ معرفته.
  Duration _anchor = Duration.zero;
  Duration _anchorAt = Duration.zero;
  Duration _now = Duration.zero;

  /// أثناء تنفيذ seek نتجاهل أحداث الموضع القديمة كي لا يقفز المؤشر للخلف.
  Duration? _seekTarget;
  int _seekGen = 0;

  bool get _hasSource => widget.url.isNotEmpty || widget.localBytes != null;
  bool get _blocked =>
      !_hasSource || (widget.pending && widget.localBytes == null);

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    if (widget.url.isNotEmpty) VoiceCache.prefetch(widget.url);
    if (widget.autoPlay) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _toggle();
      });
    }
  }

  @override
  void didUpdateWidget(VoiceBubble old) {
    super.didUpdateWidget(old);
    if (old.url != widget.url) {
      if (widget.url.isNotEmpty) VoiceCache.prefetch(widget.url);
      if (!_playing) _disposePlayer();
    }
  }

  @override
  void dispose() {
    if (_active == this) _active = null;
    _ticker.dispose();
    _disposePlayer();
    _posN.dispose();
    _drag.dispose();
    super.dispose();
  }

  void _disposePlayer() {
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
    _p?.dispose();
    _p = null;
    _ready = null;
  }

  // ───── الموضع المتحرك ─────

  int get _total {
    final d = _dur?.inMilliseconds ?? 0;
    // مدة غير منطقية (بعض ملفات الويب تعيد قيمة لانهائية) → نستخدم المدة المسجّلة.
    if (d > 0 && d < 6 * 3600 * 1000) return d;
    return (widget.secs ?? 0) * 1000;
  }

  void _syncAnchor(Duration pos) {
    _anchor = pos;
    _anchorAt = _now;
  }

  void _startTicker() {
    if (_ticker.isActive) {
      _syncAnchor(_posN.value);
      return;
    }
    _now = Duration.zero;
    _syncAnchor(_posN.value);
    _ticker.start();
  }

  void _stopTicker() {
    if (_ticker.isActive) _ticker.stop();
  }

  void _onTick(Duration elapsed) {
    _now = elapsed;
    if (!_playing || _loading || _seekTarget != null || _drag.value != null) {
      return;
    }
    final t = _total;
    if (t <= 0) return;
    final adv = ((elapsed - _anchorAt).inMicroseconds * _rate).round();
    var pos = _anchor + Duration(microseconds: adv);
    final max = Duration(milliseconds: t);
    if (pos > max) pos = max;
    _posN.value = pos;
  }

  // ───── المشغّل ─────

  /// يجهّز المصدر مرة واحدة ويبقيه محمّلاً بعد الانتهاء.
  Future<void> _prepare() => _ready ??= () async {
        final p = _p = AudioPlayer();
        _subs
          ..add(p.onPositionChanged.listen((d) {
            if (!mounted || !_playing) return;
            if (_seekTarget != null || _drag.value != null) return;
            // تصحيح الانحراف فقط عند فرق ملحوظ، فلا يرتجف المؤشر.
            if ((d - _posN.value).inMilliseconds.abs() > 350) {
              _syncAnchor(d);
            }
          }))
          ..add(p.onDurationChanged.listen((d) {
            if (mounted && d > Duration.zero) setState(() => _dur = d);
          }))
          ..add(p.onPlayerComplete.listen((_) {
            if (!mounted) return;
            _stopTicker();
            _syncAnchor(Duration.zero);
            _posN.value = Duration.zero;
            setState(() => _playing = false);
          }));
        await p.setReleaseMode(ReleaseMode.stop);
        final bytes = widget.localBytes;
        final Source src = (widget.url.isEmpty && bytes != null)
            ? BytesSource(bytes)
            : await VoiceCache.source(widget.url);
        await p.setSource(src);
      }();

  void _failed() {
    _stopTicker();
    _disposePlayer();
    if (mounted) {
      setState(() {
        _playing = false;
        _loading = false;
      });
    }
  }

  Future<void> _pause() async {
    if (mounted) setState(() => _playing = false); // الزر يستجيب فوراً
    _stopTicker();
    try {
      await _p?.pause();
    } catch (_) {}
  }

  Future<void> _toggle() async {
    if (_blocked) return;
    if (_playing) return _pause();
    if (_active != this) _active?._pause();
    _active = this;
    HapticFeedback.selectionClick();
    setState(() {
      _playing = true;
      _loading = _p == null;
    });
    try {
      await _prepare();
      if (!mounted) return;
      setState(() => _loading = false);
      if (!_playing) return; // أوقفه أثناء التحميل
      final t = _total;
      if (t > 0 && _posN.value.inMilliseconds >= t - 150) {
        _posN.value = Duration.zero;
        await _p!.seek(Duration.zero);
      }
      await _p!.setPlaybackRate(_rate);
      _startTicker();
      await _p!.resume();
      if (!mounted) return;
      if (!_playing) await _p!.pause();
    } catch (_) {
      _failed();
    }
  }

  /// تقديم/إرجاع إلى نسبة [f] من المدة. المؤشر ينتقل فوراً ولا يعود للخلف.
  Future<void> _seek(double f) async {
    if (_blocked) return;
    final t = _total;
    if (t <= 0) return;
    final ms = math.min(math.max(0, (t * f).round()), math.max(0, t - 120));
    final to = Duration(milliseconds: ms);
    final gen = ++_seekGen;
    _seekTarget = to;
    _posN.value = to;
    _syncAnchor(to);
    try {
      await _prepare();
      if (!mounted) return;
      await _p!.seek(to);
    } catch (_) {
      _failed();
    } finally {
      if (gen == _seekGen) {
        _seekTarget = null;
        _syncAnchor(to);
        if (mounted) setState(() {});
      }
    }
  }

  Future<void> _cycleRate() async {
    final next = _rate == 1 ? 1.5 : (_rate == 1.5 ? 2.0 : 1.0);
    // نثبّت الموضع الحالي قبل تغيير السرعة كي يبقى الاستيفاء متصلاً.
    _syncAnchor(_posN.value);
    setState(() => _rate = next);
    try {
      await _p?.setPlaybackRate(next);
    } catch (_) {}
  }

  // ───── الواجهة ─────

  double _progress(Duration pos, double? drag) {
    if (drag != null) return drag;
    final t = _total;
    return t <= 0 ? 0.0 : (pos.inMilliseconds / t).clamp(0.0, 1.0);
  }

  /// موجة قابلة للضغط والسحب؛ تبدأ من اليمين في الاتجاه العربي.
  Widget _seekBar() => LayoutBuilder(builder: (context, box) {
        final rtl = Directionality.of(context) == TextDirection.rtl;
        double at(Offset o) {
          final f = (o.dx / box.maxWidth).clamp(0.0, 1.0);
          return rtl ? 1 - f : f;
        }

        // منطقة لمس أعلى (40) من الموجة نفسها (26) لسهولة السحب بالإصبع.
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: _blocked ? null : (d) => _seek(at(d.localPosition)),
          onHorizontalDragStart:
              _blocked ? null : (d) => _drag.value = at(d.localPosition),
          onHorizontalDragUpdate:
              _blocked ? null : (d) => _drag.value = at(d.localPosition),
          onHorizontalDragEnd: (_) {
            final f = _drag.value;
            if (f != null) _seek(f); // يضبط _seekTarget قبل تفريغ السحب
            _drag.value = null;
          },
          onHorizontalDragCancel: () => _drag.value = null,
          child: SizedBox(
            height: 40,
            child: Center(
              child: ValueListenableBuilder<double?>(
                valueListenable: _drag,
                builder: (_, drag, __) => ValueListenableBuilder<Duration>(
                  valueListenable: _posN,
                  builder: (_, pos, __) {
                    final prog = _progress(pos, drag);
                    final active = _playing || drag != null || pos > Duration.zero;
                    return Stack(
                      alignment: Alignment.center,
                      children: [
                        _waveBars('v${widget.secs ?? 0}', prog, widget.fg, _bars,
                            playing: _playing),
                        if (active)
                          Positioned.fill(
                            child: Align(
                              alignment:
                                  AlignmentDirectional(-1 + 2 * prog, 0),
                              child: Container(
                                width: drag != null ? 13 : 9,
                                height: drag != null ? 13 : 9,
                                decoration: BoxDecoration(
                                    shape: BoxShape.circle, color: widget.fg),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        );
      });

  Widget _time() => ValueListenableBuilder<double?>(
        valueListenable: _drag,
        builder: (_, drag, __) => ValueListenableBuilder<Duration>(
          valueListenable: _posN,
          builder: (_, pos, __) {
            final t = _total;
            final shown = drag != null
                ? (t * drag) ~/ 1000
                : _playing || pos > Duration.zero
                    ? pos.inSeconds
                    : (widget.secs ?? _dur?.inSeconds ?? 0);
            return Text(ChatInputBar._mmss(shown),
                style:
                    TextStyle(color: widget.fg.withAlpha(200), fontSize: 12));
          },
        ),
      );

  @override
  Widget build(BuildContext context) {
    final spinning = _loading || (widget.pending && widget.localBytes == null);
    final started = _playing || _posN.value > Duration.zero;
    return LayoutBuilder(
      builder: (context, box) => SizedBox(
        width: box.maxWidth.isFinite ? math.min(262.0, box.maxWidth) : 262,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            InkWell(
              onTap: _blocked ? null : _toggle,
              customBorder: const CircleBorder(),
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                    shape: BoxShape.circle, color: widget.fg.withAlpha(40)),
                child: spinning
                    ? Padding(
                        padding: const EdgeInsets.all(9),
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: widget.fg),
                      )
                    : TweenAnimationBuilder<double>(
                        tween: Tween(end: _playing ? 1.0 : 0.0),
                        duration: const Duration(milliseconds: 260),
                        curve: Curves.easeInOut,
                        builder: (_, v, __) => AnimatedIcon(
                          icon: AnimatedIcons.play_pause,
                          progress: AlwaysStoppedAnimation(v),
                          color: widget.fg,
                        ),
                      ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(child: _seekBar()),
            const SizedBox(width: 8),
            _time(),
            if (started) ...[
              const SizedBox(width: 6),
              InkWell(
                onTap: _cycleRate,
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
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
            if (widget.trailing != null) ...[
              const SizedBox(width: 8),
              widget.trailing!,
            ],
          ],
        ),
      ),
    );
  }
}

/// موجة تسجيل حية: آخر عيّنات المستوى تتحرك من جهة البداية بسلاسة.
/// هالة متحركة حول زر المايك أثناء التسجيل: دوائر تتسع وتتلاشى باستمرار،
/// ويكبر القرص المركزي وتشتد الدوائر بحسب مستوى الصوت الحي.
class _MicPulse extends StatefulWidget {
  const _MicPulse({required this.level, required this.color});

  final ValueListenable<double>? level;
  final Color color;

  @override
  State<_MicPulse> createState() => _MicPulseState();
}

class _MicPulseState extends State<_MicPulse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1600))
    ..addListener(_smoothStep)
    ..repeat();
  double _smooth = 0;

  // تنعيم مستوى الصوت كي لا تهتز الحركة بحدّة (ارتفاع سريع، هبوط أبطأ).
  void _smoothStep() {
    final t = widget.level?.value ?? 0;
    _smooth += (t - _smooth) * (t > _smooth ? 0.35 : 0.12);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: CustomPaint(
          painter: _MicPulsePainter(
            t: _c,
            level: () => _smooth,
            color: widget.color,
          ),
        ),
      );
}

class _MicPulsePainter extends CustomPainter {
  _MicPulsePainter(
      {required this.t, required this.level, required this.color})
      : super(repaint: t);

  final Animation<double> t;
  final double Function() level;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final lv = level().clamp(0.0, 1.0);
    final base = size.shortestSide / 2;

    // قرص مركزي ينبض مع الصوت.
    canvas.drawCircle(
      c,
      base * (0.75 + lv * 0.55),
      Paint()..color = color.withAlpha((35 + lv * 70).round()),
    );

    // ثلاث دوائر متتابعة تتسع وتتلاشى؛ تتسع أكثر كلما علا الصوت.
    for (var i = 0; i < 3; i++) {
      final p = (t.value + i / 3) % 1.0;
      final r = base * (0.8 + p * (0.9 + lv * 1.1));
      final a = ((1 - p) * (60 + lv * 150)).round().clamp(0, 255);
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = color.withAlpha(a),
      );
    }
  }

  @override
  bool shouldRepaint(_MicPulsePainter old) => old.color != color;
}

class _RecLevels extends StatefulWidget {
  const _RecLevels({required this.level, required this.color});

  final ValueListenable<double> level;
  final Color color;

  @override
  State<_RecLevels> createState() => _RecLevelsState();
}

class _RecLevelsState extends State<_RecLevels> {
  static const _n = 36;
  final List<double> _h = List.filled(_n, 0.0, growable: true);

  @override
  void initState() {
    super.initState();
    widget.level.addListener(_onLevel);
  }

  @override
  void dispose() {
    widget.level.removeListener(_onLevel);
    super.dispose();
  }

  void _onLevel() {
    if (!mounted) return;
    setState(() {
      _h.removeAt(0);
      _h.add(widget.level.value);
    });
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 28,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            for (final v in _h)
              Expanded(
                child: Center(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 90),
                    height: 3 + v * 22,
                    margin: const EdgeInsets.symmetric(horizontal: 1),
                    decoration: BoxDecoration(
                      color: widget.color.withAlpha(110 + (v * 145).round()),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
}

/// أعمدة الموجة (ثابتة الأطوال بحسب النص المصدر).
Widget _waveBars(String seed, double progress, Color fg, int n,
        {bool playing = false}) =>
    SizedBox(
      height: 26,
      child: Row(
        children: [
          for (var i = 0; i < n; i++)
            Expanded(
              child: Center(
                child: Builder(builder: (_) {
                  // تتلوّن الأعمدة تدريجياً، وتنتفخ الأعمدة القريبة من المؤشر.
                  final f = (progress * n - i).clamp(0.0, 1.0);
                  final d = (i + 0.5 - progress * n).abs();
                  final bump = playing && d < 3 ? 6.0 * (1 - d / 3) : 0.0;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 120),
                    height: math.min(
                        26.0,
                        6.0 +
                            ((seed.hashCode.abs() + i * 37) * (i + 3)) % 18 +
                            bump),
                    margin: const EdgeInsets.symmetric(horizontal: 1),
                    decoration: BoxDecoration(
                      color: fg.withAlpha((85 + 170 * f).round()),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  );
                }),
              ),
            ),
        ],
      ),
    );

/// رسالة صوتية همس لم تُفتح بعد: قفل وموجة ثابتة حتى الضغط المطوّل.
class LockedVoice extends StatelessWidget {
  const LockedVoice({super.key, this.secs, required this.fg, this.trailing});

  final int? secs;
  final Color fg;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) => SizedBox(
          width: box.maxWidth.isFinite ? math.min(262.0, box.maxWidth) : 262,
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                    shape: BoxShape.circle, color: fg.withAlpha(40)),
                child: Icon(Icons.lock_outline_rounded, color: fg, size: 18),
              ),
              const SizedBox(width: 8),
              Expanded(child: _waveBars('lock', 0, fg, 16)),
              const SizedBox(width: 8),
              Text(ChatInputBar._mmss(secs ?? 0),
                  style: TextStyle(color: fg.withAlpha(200), fontSize: 12)),
              if (trailing != null) ...[
                const SizedBox(width: 8),
                trailing!,
              ],
            ],
          ),
        ),
      );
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


/// «يكتب الآن» أو «يسجّل صوتاً» مع انتقال ناعم بينهما وظهور/اختفاء متدرّج.
class ChatPresenceIndicator extends StatelessWidget {
  const ChatPresenceIndicator(
      {super.key, required this.recording, required this.typing});

  final bool recording;
  final bool typing;

  @override
  Widget build(BuildContext context) {
    final Widget? child = recording
        ? const _RecordingPresence(key: ValueKey('rec'))
        : typing
            ? const Padding(
                key: ValueKey('typ'),
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: TypingDrops(),
              )
            : null;
    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      alignment: Alignment.bottomCenter,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 240),
        switchInCurve: Curves.easeOutBack,
        switchOutCurve: Curves.easeIn,
        transitionBuilder: (c, a) => FadeTransition(
          opacity: a,
          child: SlideTransition(
            position: Tween(begin: const Offset(0, 0.4), end: Offset.zero)
                .animate(a),
            child: c,
          ),
        ),
        child: child ?? const SizedBox(key: ValueKey('none'), width: double.infinity),
      ),
    );
  }
}

class _RecordingPresence extends StatefulWidget {
  const _RecordingPresence({super.key});

  @override
  State<_RecordingPresence> createState() => _RecordingPresenceState();
}

class _RecordingPresenceState extends State<_RecordingPresence>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1100))
    ..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final red = context.colors.error;
    return Align(
      alignment: AlignmentDirectional.centerEnd,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, __) {
            final t = _c.value * 2 * math.pi;
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Transform.scale(
                  scale: 1 + 0.18 * math.sin(t),
                  child: Icon(Icons.mic_rounded, size: 16, color: red),
                ),
                const SizedBox(width: 6),
                // أعمدة موجة صغيرة تتراقص بالتتابع.
                SizedBox(
                  height: 16,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      for (var i = 0; i < 5; i++)
                        Container(
                          width: 3,
                          height: 4 + 10 * (0.5 + 0.5 * math.sin(t * 1.0 - i * 0.9)),
                          margin: const EdgeInsets.symmetric(horizontal: 1),
                          decoration: BoxDecoration(
                            color: red.withAlpha(200),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Text('يسجّل صوتاً الآن…',
                    style: TextStyle(color: context.muted, fontSize: 12)),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// زر النزول لآخر رسالة: يظهر بتكبير ناعم، وعدّاد غير المقروء ينبض عند كل رسالة.
class ScrollDownButton extends StatelessWidget {
  const ScrollDownButton(
      {super.key,
      required this.visible,
      required this.unread,
      required this.onTap});

  final bool visible;
  final int unread;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    return IgnorePointer(
      ignoring: !visible,
      child: AnimatedScale(
        scale: visible ? 1 : 0,
        duration: const Duration(milliseconds: 320),
        curve: visible ? Curves.easeOutBack : Curves.easeIn,
        child: AnimatedOpacity(
          opacity: visible ? 1 : 0,
          duration: const Duration(milliseconds: 200),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Material(
                color: cs.surface,
                elevation: 3,
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: onTap,
                  child: SizedBox(
                    width: 42,
                    height: 42,
                    child: Icon(Icons.keyboard_arrow_down_rounded,
                        color: cs.onSurface),
                  ),
                ),
              ),
              if (unread > 0)
                PositionedDirectional(
                  top: -6,
                  start: -4,
                  child: TweenAnimationBuilder<double>(
                    // المفتاح يتغير مع العدد فتُعاد النبضة.
                    key: ValueKey(unread),
                    tween: Tween(begin: 0.5, end: 1),
                    duration: const Duration(milliseconds: 450),
                    curve: Curves.elasticOut,
                    builder: (_, v, child) =>
                        Transform.scale(scale: v, child: child),
                    child: Container(
                      constraints:
                          const BoxConstraints(minWidth: 20, minHeight: 20),
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: cs.primary,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        toArabicDigits(unread > 99 ? '99+' : '$unread'),
                        style: TextStyle(
                            color: cs.onPrimary,
                            fontSize: 11,
                            fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// حذف الرسالة: تنكمش وتتلاشى ثم تُغلق مساحتها بسلاسة.
class CollapseOut extends StatelessWidget {
  const CollapseOut({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 1, end: 0),
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInCubic,
        builder: (_, v, c) => ClipRect(
          child: Align(
            alignment: Alignment.center,
            heightFactor: v,
            child: Opacity(
              opacity: v,
              child: Transform.scale(scale: 0.9 + 0.1 * v, child: c),
            ),
          ),
        ),
        child: child,
      );
}
