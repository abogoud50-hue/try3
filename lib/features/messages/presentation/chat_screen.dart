import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../app_studio.dart';
import '../../../core/config/supabase_config.dart';
import '../../../core/services/sound_service.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../data/models/app_user.dart';
import '../../../data/models/chat_message.dart';
import '../../../data/providers.dart';
import '../../../core/icons/app_icons.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/drop.dart';
import '../../home/presentation/widgets/comment_options_menu.dart';
import 'chat_widgets.dart';

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key, required this.user});

  final AppUser user;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _ctrl = TextEditingController();
  final _scroll = ScrollController();
  final _focus = FocusNode();
  ChatMessage? _replyTo;
  ChatMessage? _editing;
  final Map<String, GlobalKey> _tileKeys = {};
  OptionsMenuCtl? _opt;
  bool _optDown = false;
  Offset _optPos = Offset.zero;

  GlobalKey _tileKey(String id) => _tileKeys.putIfAbsent(id, GlobalKey.new);
  List<ChatMessage> _msgs = const [];
  bool _loading = true;
  bool _sending = false;
  RealtimeChannel? _channel;
  RealtimeChannel? _typing;
  Timer? _typingTimer;
  bool _otherTyping = false;
  DateTime _lastTypingSent = DateTime(0);

  void _subscribeTyping(String me) {
    final ids = [me, widget.user.id]..sort();
    _typing = Supabase.instance.client
        .channel('typing-${ids.join('-')}')
        .onBroadcast(
          event: 'typing',
          callback: (p) {
            if (!mounted || p['from'] != widget.user.id) return;
            _typingTimer?.cancel();
            _typingTimer = Timer(const Duration(seconds: 3), () {
              if (mounted) setState(() => _otherTyping = false);
            });
            setState(() => _otherTyping = true);
            _toBottom();
          },
        )
        .subscribe();
  }

  void _notifyTyping(String text) {
    final now = DateTime.now();
    if (text.trim().isEmpty ||
        now.difference(_lastTypingSent).inMilliseconds < 2000) {
      return;
    }
    _lastTypingSent = now;
    _typing?.sendBroadcastMessage(
        event: 'typing',
        payload: {'from': ref.read(currentUserProvider).id});
  }

  @override
  void initState() {
    super.initState();
    _load();
    _subscribe();
  }

  @override
  void dispose() {
    final o = _opt;
    if (o != null) {
      o.entry.remove();
      o.dispose();
    }
    final ch = _channel;
    if (ch != null) Supabase.instance.client.removeChannel(ch);
    final typing = _typing;
    if (typing != null) Supabase.instance.client.removeChannel(typing);
    _typingTimer?.cancel();
    _ctrl.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _subscribe() {
    if (!SupabaseConfig.isConfigured) return;
    final me = ref.read(currentUserProvider).id;
    if (me.isEmpty) return;
    _subscribeTyping(me);
    _channel = Supabase.instance.client
        .channel('chat-$me-${widget.user.id}')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'receiver_id',
            value: me,
          ),
          callback: (p) {
            if (p.newRecord['sender_id'] == widget.user.id) {
              _typingTimer?.cancel();
              if (mounted) setState(() => _otherTyping = false);
              _load();
            }
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'sender_id',
            value: me,
          ),
          // الطرف الآخر قرأ رسائلي ← تتحول العلامة إلى صحّين.
          callback: (p) {
            if (p.newRecord['receiver_id'] == widget.user.id) _refreshOnly();
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'receiver_id',
            value: me,
          ),
          // الطرف الآخر عدّل رسالة.
          callback: (p) {
            if (p.newRecord['sender_id'] == widget.user.id) _refreshOnly();
          },
        )
        .subscribe();
  }

  Future<void> _load() async {
    try {
      final social = ref.read(socialRepositoryProvider);
      final list = await social.thread(widget.user.id);
      if (!mounted) return;
      setState(() {
        _msgs = list;
        _loading = false;
      });
      _toBottom();
      await social.markThreadRead(widget.user.id);
      if (mounted) ref.invalidate(conversationsProvider);
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _refreshOnly() async {
    try {
      final list =
          await ref.read(socialRepositoryProvider).thread(widget.user.id);
      if (mounted) setState(() => _msgs = list);
    } catch (_) {}
  }

  void _startReply(ChatMessage m) {
    final wasEditing = _editing != null;
    setState(() {
      _replyTo = m;
      _editing = null;
    });
    if (wasEditing) _ctrl.clear();
    _focus.requestFocus();
  }

  String _nameOf(ChatMessage m) => m.mine ? 'أنت' : widget.user.name;

  ChatQuote? _quoteFor(ChatMessage m) {
    final id = m.replyToId;
    if (id == null) return null;
    for (final o in _msgs) {
      if (o.id == id) return ChatQuote(name: _nameOf(o), text: o.text);
    }
    return const ChatQuote(name: 'رسالة', text: 'رسالة غير متاحة');
  }

  void _toBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }

  Future<void> _send() async {
    final text = _ctrl.text.trim();
    if (text.isEmpty || _sending) return;
    final editing = _editing;
    if (editing != null) {
      await _saveEdit(editing, text);
      return;
    }
    setState(() => _sending = true);
    try {
      await ref
          .read(socialRepositoryProvider)
          .sendMessage(widget.user.id, text, replyTo: _replyTo?.id);
      final c = AppStudio.config.value;
      if (c.flag('msgSoundOn')) {
        AppSounds.play(c.str('msgSendSound'), volume: c.dbl('msgVolume'));
      }
      _ctrl.clear();
      if (mounted) setState(() => _replyTo = null);
      await _load();
      if (mounted) ref.invalidate(conversationsProvider);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذّر إرسال الرسالة')),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  // ───── قائمة الضغط المطوّل: نسخ / تعديل / إعادة إرسال / حذف ─────

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  void _startEdit(ChatMessage m) {
    setState(() {
      _editing = m;
      _replyTo = null;
    });
    _ctrl.value = TextEditingValue(
      text: m.text,
      selection: TextSelection.collapsed(offset: m.text.length),
    );
    _focus.requestFocus();
  }

  void _cancelCompose() {
    setState(() {
      _replyTo = null;
      _editing = null;
    });
    _ctrl.clear();
  }

  Future<void> _saveEdit(ChatMessage m, String text) async {
    if (text == m.text) {
      _cancelCompose();
      return;
    }
    setState(() => _sending = true);
    try {
      await ref.read(socialRepositoryProvider).editMessage(m.id, text);
      _ctrl.clear();
      if (mounted) setState(() => _editing = null);
      await _load();
      if (mounted) ref.invalidate(conversationsProvider);
    } catch (_) {
      _toast('تعذّر تعديل الرسالة. تأكد من تشغيل update30.sql');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _resend(ChatMessage m) async {
    if (_sending) return;
    setState(() => _sending = true);
    try {
      await ref.read(socialRepositoryProvider).sendMessage(widget.user.id, m.text);
      final c = AppStudio.config.value;
      if (c.flag('msgSoundOn')) {
        AppSounds.play(c.str('msgSendSound'), volume: c.dbl('msgVolume'));
      }
      await _load();
      if (mounted) ref.invalidate(conversationsProvider);
    } catch (_) {
      _toast('تعذّر إعادة إرسال الرسالة');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _delete(ChatMessage m) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف الرسالة؟'),
        content: const Text('ستُحذف الرسالة لدى الطرفين ولا يمكن التراجع.'),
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
      await ref.read(socialRepositoryProvider).deleteMessage(m.id);
      if (!mounted) return;
      setState(() {
        _msgs = _msgs.where((x) => x.id != m.id).toList();
        if (_replyTo?.id == m.id) _replyTo = null;
        if (_editing?.id == m.id) {
          _editing = null;
          _ctrl.clear();
        }
      });
      ref.invalidate(conversationsProvider);
    } catch (_) {
      _toast('تعذّر حذف الرسالة. تأكد من تشغيل update30.sql');
    }
  }

  /// صفوف الشرائح تحت الرسالة (أو فوقها إن ضاق المكان)، مصطفّة مع جهة
  /// الفقاعة، وتلتف على سطرين إن لم تتسع في سطر واحد.
  List<Rect> _chipRects(Rect tile, int n, double w, bool bubbleOnRight) {
    const h = 30.0, gap = 6.0, edge = 8.0;
    final mq = MediaQuery.of(context);
    final sw = mq.size.width;
    final perRow =
        ((sw - 2 * edge + gap) / (w + gap)).floor().clamp(1, n).toInt();
    final rows = (n / perRow).ceil();
    final blockH = rows * h + (rows - 1) * gap;
    final maxBottom = mq.size.height - mq.padding.bottom - edge;
    var top = tile.bottom + 4;
    if (top + blockH > maxBottom) top = tile.top - 4 - blockH;
    top = top.clamp(mq.padding.top + edge, maxBottom - blockH).toDouble();
    final out = <Rect>[];
    for (var i = 0; i < n; i++) {
      final r = i ~/ perRow;
      final k = i % perRow;
      final inRow = (n - r * perRow).clamp(1, perRow).toInt();
      final rowW = inRow * w + (inRow - 1) * gap;
      final anchor = bubbleOnRight ? tile.right - rowW : tile.left;
      final left0 =
          anchor.clamp(edge, (sw - edge - rowW).clamp(edge, sw)).toDouble();
      final x = bubbleOnRight
          ? left0 + rowW - w - k * (w + gap)
          : left0 + k * (w + gap);
      out.add(Rect.fromLTWH(x, top + r * (h + gap), w, h));
    }
    return out;
  }

  Future<void> _openOptions(ChatMessage m, {required Offset start}) async {
    if (_opt != null) return;
    final ro = _tileKeys[m.id]?.currentContext?.findRenderObject();
    if (ro is! RenderRepaintBoundary || !ro.attached || !ro.hasSize) return;
    final rect = ro.localToGlobal(Offset.zero) & ro.size;
    final ratio = MediaQuery.of(context).devicePixelRatio;
    ui.Image? img;
    try {
      img = await ro.toImage(pixelRatio: ratio);
    } catch (_) {}
    if (!mounted || _opt != null) {
      img?.dispose();
      return;
    }
    final items = <OptionItem>[
      OptionItem(Icons.copy_rounded, 'نسخ', () {
        Clipboard.setData(ClipboardData(text: m.text));
        _toast('تم نسخ الرسالة');
      }),
      if (m.mine) ...[
        OptionItem(Icons.edit_outlined, 'تعديل', () => _startEdit(m)),
        OptionItem(Icons.refresh_rounded, 'إعادة إرسال', () => _resend(m)),
        OptionItem(Icons.delete_outline_rounded, 'حذف', () => _delete(m),
            danger: true),
      ],
    ];
    final w = optionChipWidth(context, items);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final ctl = OptionsMenuCtl(
      tileRect: rect,
      image: img,
      rects: _chipRects(rect, items.length, w, m.mine == rtl),
      items: items,
      start: start,
      dragging: _optDown,
      onSelect: _optSelect,
      onClose: _optClose,
    );
    _opt = ctl;
    ctl.entry = OverlayEntry(builder: ctl.build);
    Overlay.of(context, rootOverlay: true).insert(ctl.entry);
    HapticFeedback.mediumImpact();
    if (_optDown) ctl.move(_optPos);
  }

  void _optClose() {
    final c = _opt;
    if (c == null) return;
    _opt = null;
    c.entry.remove();
    WidgetsBinding.instance.addPostFrameCallback((_) => c.dispose());
  }

  void _optSelect(int i) {
    final c = _opt;
    if (c == null) return;
    final item = c.items[i];
    _optClose();
    HapticFeedback.selectionClick();
    item.onTap();
  }

  void _optEnd(LongPressEndDetails d) {
    _optDown = false;
    final c = _opt;
    if (c == null) return;
    c.dragging = false;
    final h = c.hot.value;
    if (h != null) {
      _optSelect(h);
    } else if ((d.globalPosition - c.start).distance > 45) {
      _optClose();
    }
    // رُفع الإصبع دون تحريك: تبقى القائمة مفتوحة ليُضغط على خيار.
  }

  @override
  Widget build(BuildContext context) => StudioBuilder(builder: _page);

  Widget _page(BuildContext context, AppCfg cfg) {
    final b = Theme.of(context).brightness;
    final pad = cfg.dbl('chListPad');
    return Scaffold(
      backgroundColor: cfg.hasModeColor('chBg', b == Brightness.dark)
          ? cfg.modeColor('chBg', b, Theme.of(context).scaffoldBackgroundColor)
          : null,
      appBar: AppBar(
        title: Row(
          children: [
            if (cfg.flag('chShowAppBarAvatar')) ...[
              UserAvatar(
                  user: widget.user,
                  radius: cfg.dbl('chAppBarAvatar'),
                  openProfile: true),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: Text(widget.user.name, overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: _loading
                ? const SkeletonList()
                : _msgs.isEmpty
                    ? chatHint(context, cfg.str('chEmptyText'))
                    : ListView.builder(
                        controller: _scroll,
                        padding: EdgeInsets.all(pad),
                        itemCount: _msgs.length,
                        itemBuilder: (context, i) {
                          final m = _msgs[i];
                          // صورة الطرف الآخر تظهر عند آخر رسالة في مجموعته.
                          final lastOfGroup = i == _msgs.length - 1 ||
                              _msgs[i + 1].mine != m.mine;
                          return ChatBubble(
                            mine: m.mine,
                            text: m.text,
                            time: m.createdAt,
                            quote: _quoteFor(m),
                            readState: !m.mine
                                ? ChatReadState.none
                                : (m.isRead
                                    ? ChatReadState.read
                                    : ChatReadState.sent),
                            reserveAvatar: !m.mine,
                            avatar: !m.mine && lastOfGroup
                                ? UserAvatar(
                                    user: widget.user,
                                    radius: 14,
                                    openProfile: true)
                                : null,
                            onReply: () => _startReply(m),
                            edited: m.editedAt != null,
                            bubbleKey: _tileKey(m.id),
                            onLongPressStart: (d) {
                              _optDown = true;
                              _optPos = d.globalPosition;
                              _openOptions(m, start: d.globalPosition);
                            },
                            onLongPressMoveUpdate: (d) {
                              _optPos = d.globalPosition;
                              _opt?.move(d.globalPosition);
                            },
                            onLongPressEnd: _optEnd,
                            onLongPressCancel: () {
                              _optDown = false;
                              if (_opt?.dragging ?? false) _optClose();
                            },
                          );
                        },
                      ),
          ),
          if (_otherTyping && cfg.flag('chShowTyping'))
            const Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: TypingDrops(),
              ),
            ),
          if (_editing != null)
            ReplyBar(
              name: _nameOf(_editing!),
              title: 'تعديل الرسالة',
              text: _editing!.text,
              onClose: _cancelCompose,
            )
          else if (_replyTo != null)
            ReplyBar(
              name: _nameOf(_replyTo!),
              text: _replyTo!.text,
              onClose: () => setState(() => _replyTo = null),
            ),
          SafeArea(
            top: false,
            child: ChatInputBar(
              focusNode: _focus,
              controller: _ctrl,
              onChanged: _notifyTyping,
              onSend: _send,
              sending: _sending,
            ),
          ),
        ],
      ),
    );
  }
}
