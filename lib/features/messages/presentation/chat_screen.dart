import 'dart:async';

import 'package:flutter/material.dart';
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
    final ch = _channel;
    if (ch != null) Supabase.instance.client.removeChannel(ch);
    final typing = _typing;
    if (typing != null) Supabase.instance.client.removeChannel(typing);
    _typingTimer?.cancel();
    _ctrl.dispose();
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
    setState(() => _sending = true);
    try {
      await ref.read(socialRepositoryProvider).sendMessage(widget.user.id, text);
      final c = AppStudio.config.value;
      if (c.flag('msgSoundOn')) {
        AppSounds.play(c.str('msgSendSound'), volume: c.dbl('msgVolume'));
      }
      _ctrl.clear();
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
                          return ChatBubble(
                              mine: m.mine, text: m.text, time: m.createdAt);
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
          SafeArea(
            top: false,
            child: ChatInputBar(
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
