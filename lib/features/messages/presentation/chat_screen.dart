import '../../../core/widgets/loading_badge.dart';
import 'dart:async';
import 'dart:io' show File;
import 'dart:math' as math;
import 'package:http/http.dart' as http;
import 'package:share_plus/share_plus.dart' show Share;
import 'chat_backdrop.dart';
import 'link_preview.dart';
import '../../../core/widgets/image_editor.dart';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../app_studio.dart';
import '../../../core/config/supabase_config.dart';
import '../../../core/services/sound_service.dart';
import '../../../core/services/voice_cache.dart';
import '../../../core/theme/theme_x.dart';
import '../../../core/utils/arabic_numbers.dart';
import '../../../core/widgets/app_logo.dart' show BawhLogo;
import '../../../core/widgets/open_profile.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../data/models/app_user.dart';
import '../../../data/models/chat_message.dart';
import '../../../data/providers.dart';
import '../../../core/icons/app_icons.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/drop.dart';
import '../../home/presentation/widgets/comment_options_menu.dart';
import 'chat_archive.dart';
import 'chat_theme.dart';
import 'chat_widgets.dart';

/// رسالة قيد الإرسال: تظهر فوراً بمؤشر تحميل ثم تُستبدل بالرسالة الحقيقية.
class _Pend {
  _Pend(this.id, this.kind,
      {this.text = '',
      this.bytes,
      this.mime = '',
      this.secs,
      this.replyTo,
      this.whisper = false});

  final String id;

  /// text | image | audio
  final String kind;
  final String text, mime;
  final Uint8List? bytes;
  final int? secs;
  final String? replyTo;
  final bool whisper;
  final DateTime createdAt = DateTime.now();
  bool failed = false;
  DateTime? expiresAt;

  ChatMessage toMessage() => ChatMessage(
        id: id,
        mine: true,
        text: text,
        createdAt: createdAt,
        replyToId: replyTo,
        mediaType: kind == 'text' ? null : kind,
        mediaSecs: secs,
        whisper: whisper,
        expiresAt: expiresAt,
      );
}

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
  // يبقى العرض على آخر رسالة عند فتح الكيبورد أو تحميل الصور.
  bool _stick = true;
  // زر النزول لآخر رسالة وعدّاد غير المقروء أثناء التصفح للأعلى.
  bool _showDown = false;
  int _seenCount = 0;
  // المستخدم يسحب/يمرّر بنفسه: لا نعيده للأسفل تلقائياً.
  bool _userScrolling = false;
  // تحميل الرسائل الأقدم عند الوصول لأعلى المحادثة.
  static const int _pageSize = 60;
  bool _hasMore = true;
  bool _loadingOlder = false;
  // رسائل قيد حركة الحذف.
  final Set<String> _goneIds = {};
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
  final List<_Pend> _pend = [];
  int _pendSeq = 0;

  List<ChatMessage> get _all => [..._msgs, for (final p in _pend) p.toMessage()];
  _Pend? _pendOf(String id) {
    for (final p in _pend) {
      if (p.id == id) return p;
    }
    return null;
  }
  RealtimeChannel? _channel;
  RealtimeChannel? _typing;
  Timer? _typingTimer;
  bool _otherTyping = false;
  DateTime _lastTypingSent = DateTime(0);

  // التسجيل الصوتي
  final AudioRecorder _rec = AudioRecorder();
  bool _recording = false;
  int _recSecs = 0;
  Timer? _recTimer;
  final Stopwatch _recWatch = Stopwatch();
  bool _recBusy = false; // يمنع تداخل بدء/إنهاء التسجيل عند الضغط المتكرر
  bool _holdRec = false; // التسجيل الحالي بالضغط المطوّل على المايك
  bool? _releaseSend; // رُفع الإصبع قبل أن يبدأ التسجيل فعلياً
  StreamSubscription<Amplitude>? _ampSub;
  final ValueNotifier<double> _recLevel = ValueNotifier(0);

  // خيارات الإرسال: رسالة مؤقتة، وحضور التسجيل الصوتي.
  Duration? _ttl;
  Timer? _tick;
  bool _otherRecording = false;
  Timer? _recSeenTimer;
  int _pinIdx = 0;
  List<String> _quick = const [];
  static const _defaultQuick = [
    'تمام 👍',
    'أنا في الطريق',
    'شكراً لك',
    'لحظة وأرد عليك',
  ];

  // الهمس والثيم المشترك
  bool _whisper = false;
  String? _revealed;
  String _themeId = 'default';
  RealtimeChannel? _themeCh;

  // التفاعلات والقفز للاقتباس
  Map<String, List<MessageReaction>> _reacts = const {};
  RealtimeChannel? _reactCh;
  String? _flash;
  String? _timeFor; // الرسالة التي ظهر وقتها بالضغط
  static const _reactionIds = ['heart', 'laugh', 'wow', 'sad', 'angry'];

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
            setState(() {
              _otherTyping = true;
              _otherRecording = false;
            });
            if (_stick) _toBottom();
          },
        )
        .onBroadcast(
          event: 'rec',
          callback: (p) {
            if (!mounted || p['from'] != widget.user.id) return;
            _recSeenTimer?.cancel();
            _recSeenTimer = Timer(const Duration(seconds: 4), () {
              if (mounted) setState(() => _otherRecording = false);
            });
            setState(() => _otherRecording = true);
            if (_stick) _toBottom();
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
    _focus.addListener(() {
      if (!_focus.hasFocus) return;
      _stick = true;
      _toBottom();
    });
    _load();
    _subscribe();
    _loadTheme();
    _loadBg();
    _loadQuick();
    // يُسقط المنتهية ويحدّث عدّادات الوسوم.
    _tick = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted) return;
      setState(() => _msgs = [for (final m in _msgs) if (!m.isExpired) m]);
    });
  }

  // خلفية المحادثة: صورة من الهاتف تُحفظ محلياً لكل محادثة.
  Uint8List? _bgBytes;
  String get _bgKey => 'chat_bg_${widget.user.id}';

  Future<void> _loadBg() async {
    try {
      final v = (await SharedPreferences.getInstance()).getString(_bgKey);
      if (v != null && mounted) setState(() => _bgBytes = base64Decode(v));
    } catch (_) {}
  }

  Future<void> _changeBg() async {
    final act = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('اختيار صورة من الهاتف'),
            onTap: () => Navigator.pop(ctx, 'pick'),
          ),
          if (_bgBytes != null)
            ListTile(
              leading: const Icon(Icons.hide_image_outlined),
              title: const Text('إزالة الخلفية'),
              onTap: () => Navigator.pop(ctx, 'clear'),
            ),
        ]),
      ),
    );
    if (act == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (act == 'clear') {
        await prefs.remove(_bgKey);
        if (mounted) setState(() => _bgBytes = null);
        return;
      }
      final x = await ImagePicker().pickImage(
          source: ImageSource.gallery, maxWidth: 1400, imageQuality: 70);
      if (x == null) return;
      final bytes = await x.readAsBytes();
      await prefs.setString(_bgKey, base64Encode(bytes));
      if (mounted) setState(() => _bgBytes = bytes);
    } catch (_) {
      _toast('تعذّر تغيير الخلفية');
    }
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
    _recSeenTimer?.cancel();
    _tick?.cancel();
    _recTimer?.cancel();
    _ampSub?.cancel();
    _recLevel.dispose();
    final rc = _reactCh;
    if (rc != null) Supabase.instance.client.removeChannel(rc);
    final tc = _themeCh;
    if (tc != null) Supabase.instance.client.removeChannel(tc);
    _rec.dispose();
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

  Future<void> _loadTheme() async {
    try {
      final t =
          await ref.read(socialRepositoryProvider).chatTheme(widget.user.id);
      if (mounted && t != null) setState(() => _themeId = t);
    } catch (_) {}
    if (!SupabaseConfig.isConfigured) return;
    final me = ref.read(currentUserProvider).id;
    if (me.isEmpty) return;
    final ids = [me, widget.user.id]..sort();
    _themeCh = Supabase.instance.client
        .channel('theme-${ids.join('-')}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'chat_themes',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_a',
            value: ids[0],
          ),
          callback: (p) {
            final r = p.newRecord;
            if (r['user_b'] == ids[1] && mounted) {
              setState(() => _themeId = (r['theme'] as String?) ?? 'default');
            }
          },
        )
        .subscribe();
  }

  Future<void> _loadReacts() async {
    try {
      final r = await ref
          .read(socialRepositoryProvider)
          .messageReactions([for (final m in _msgs) m.id]);
      if (mounted) setState(() => _reacts = r);
    } catch (_) {}
    if (_reactCh == null && SupabaseConfig.isConfigured) {
      _reactCh = Supabase.instance.client
          .channel('react-${widget.user.id}')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'message_reactions',
            callback: (_) => _loadReacts(),
          )
          .subscribe();
    }
  }

  Future<void> _react(ChatMessage m, String reaction) async {
    final me = ref.read(currentUserProvider).id;
    final list = [...(_reacts[m.id] ?? const <MessageReaction>[])];
    final mineIdx = list.indexWhere((r) => r.userId == me);
    final same = mineIdx >= 0 && list[mineIdx].reaction == reaction;
    if (mineIdx >= 0) list.removeAt(mineIdx);
    if (!same) list.add(MessageReaction(me, reaction));
    setState(() => _reacts = {..._reacts, m.id: list});
    try {
      await ref.read(socialRepositoryProvider).reactToMessage(m.id, reaction);
    } catch (_) {
      _toast('تعذّر التفاعل. تأكد من تشغيل update33.sql');
      _loadReacts();
    }
  }

  void _pickReaction(ChatMessage m) {
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              for (final id in _reactionIds)
                InkResponse(
                  radius: 30,
                  onTap: () {
                    Navigator.of(ctx).pop();
                    _react(m, id);
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Image.asset('assets/reactions/$id.png',
                        width: 38, height: 38),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _jumpTo(String? id) async {
    if (id == null) return;
    var ctx = _tileKeys[id]?.currentContext;
    if (ctx == null) {
      // الرسالة بعيدة ولم تُبنَ بعد: قفزة تقريبية بحسب ترتيبها ثم إعادة المحاولة.
      final all = _all;
      final i = all.indexWhere((m) => m.id == id);
      if (i < 0 || !_scroll.hasClients) {
        _toast('الرسالة الأصلية بعيدة أو محذوفة');
        return;
      }
      for (var k = 0; k < 4 && ctx == null; k++) {
        final max = _scroll.position.maxScrollExtent;
        _scroll.jumpTo((max * i / math.max(1, all.length - 1))
            .clamp(0.0, max)
            .toDouble());
        await Future<void>.delayed(const Duration(milliseconds: 80));
        ctx = _tileKeys[id]?.currentContext;
      }
      if (ctx == null) {
        _toast('الرسالة الأصلية بعيدة أو محذوفة');
        return;
      }
    }
    await Scrollable.ensureVisible(ctx,
        alignment: 0.35, duration: const Duration(milliseconds: 350));
    if (!mounted) return;
    setState(() => _flash = id);
    Future.delayed(const Duration(milliseconds: 1200), () {
      if (mounted && _flash == id) setState(() => _flash = null);
    });
  }

  static String _dayLabel(DateTime t) {
    final now = DateTime.now();
    final a = DateTime(t.year, t.month, t.day);
    final b = DateTime(now.year, now.month, now.day);
    final d = b.difference(a).inDays;
    if (d == 0) return 'اليوم';
    if (d == 1) return 'أمس';
    return toArabicDigits('${t.day}/${t.month}/${t.year}');
  }

  Future<void> _pickTheme(ChatTheme t) async {
    final old = _themeId;
    setState(() => _themeId = t.id);
    try {
      await ref.read(socialRepositoryProvider).setChatTheme(widget.user.id, t.id);
    } catch (_) {
      if (mounted) setState(() => _themeId = old);
      _toast('تعذّر تغيير الثيم. تأكد من تشغيل update32.sql');
    }
  }

  /// رُفع الإصبع عن رسالة همس: تختفي هنا وعند الخادم.
  Future<void> _endWhisper(ChatMessage m) async {
    if (_revealed != m.id) return;
    setState(() {
      _revealed = null;
      _msgs = [for (final x in _msgs) x.id == m.id ? x.seen() : x];
    });
    try {
      await ref.read(socialRepositoryProvider).markWhisperSeen(m.id);
      if (mounted) ref.invalidate(conversationsProvider);
    } catch (_) {}
  }

  Future<void> _load() async {
    try {
      final social = ref.read(socialRepositoryProvider);
      final raw = await social.thread(widget.user.id, limit: _pageSize);
      final list = [
        for (final m in raw)
          if (!m.isExpired) m
      ];
      if (!mounted) return;
      setState(() {
        _msgs = list;
        _hasMore = raw.length >= _pageSize;
        _loading = false;
      });
      _toBottom();
      _loadReacts();
      await social.markThreadRead(widget.user.id);
      if (mounted) ref.invalidate(conversationsProvider);
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _refreshOnly() async {
    try {
      final raw = await ref
          .read(socialRepositoryProvider)
          .thread(widget.user.id, limit: _pageSize);
      final fresh = [
        for (final m in raw)
          if (!m.isExpired) m
      ];
      if (!mounted) return;
      setState(() {
        // نحتفظ بالرسائل الأقدم التي حمّلها المستخدم بالتمرير للأعلى.
        final full = raw.length >= _pageSize && raw.isNotEmpty;
        final cut = raw.isEmpty ? null : raw.first.createdAt;
        final older = !full || cut == null
            ? const <ChatMessage>[]
            : [
                for (final m in _msgs)
                  if (m.createdAt.isBefore(cut)) m
              ];
        if (!full) _hasMore = false;
        _msgs = [...older, ...fresh];
      });
      _loadReacts();
    } catch (_) {}
  }

  /// يجلب صفحة من الرسائل الأقدم ويضيفها أعلى المحادثة دون تحريك الموضع الحالي.
  Future<void> _loadOlder() async {
    if (_loadingOlder || !_hasMore || _loading || _msgs.isEmpty) return;
    setState(() => _loadingOlder = true);
    try {
      final raw = await ref.read(socialRepositoryProvider).thread(
          widget.user.id,
          before: _msgs.first.createdAt,
          limit: _pageSize);
      if (!mounted) return;
      final have = {for (final m in _msgs) m.id};
      final older = [
        for (final m in raw)
          if (!m.isExpired && !have.contains(m.id)) m
      ];
      setState(() {
        _msgs = [...older, ..._msgs];
        _hasMore = raw.length >= _pageSize;
        _loadingOlder = false;
      });
      if (older.isNotEmpty) _loadReacts();
    } catch (_) {
      if (mounted) setState(() => _loadingOlder = false);
    }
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

  String _previewOf(ChatMessage m) => m.whisper
      ? '🤫 رسالة همس'
      : m.text.isNotEmpty
      ? m.text
      : (m.isImage ? '📷 صورة' : (m.isAudio ? '🎤 رسالة صوتية' : ''));

  ChatQuote? _quoteFor(ChatMessage m) {
    final id = m.replyToId;
    if (id == null) return null;
    for (final o in _msgs) {
      if (o.id == id) return ChatQuote(name: _nameOf(o), text: _previewOf(o));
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

  void _sendSound() {
    final c = AppStudio.config.value;
    if (c.flag('msgSoundOn')) {
      AppSounds.play(c.str('msgSendSound'), volume: c.dbl('msgVolume'));
    }
  }

  /// تظهر الرسالة في المحادثة فوراً بمؤشر تحميل، ويكمل الإرسال في الخلفية.
  void _enqueue(_Pend p) {
    final t = _ttl;
    p.expiresAt = t == null ? null : DateTime.now().add(t);
    setState(() {
      _pend.add(p);
      _replyTo = null;
      _whisper = false;
      _ttl = null;
    });
    _stick = true;
    _toBottom();
    _sendSound();
    unawaited(_deliver(p));
  }

  Future<void> _deliver(_Pend p) async {
    if (mounted) setState(() => p.failed = false);
    try {
      final repo = ref.read(socialRepositoryProvider);
      if (p.kind == 'text') {
        await repo.sendMessage(widget.user.id, p.text,
            replyTo: p.replyTo,
            whisper: p.whisper,
            expiresAt: p.expiresAt);
      } else {
        await repo.sendMedia(widget.user.id, p.bytes!, p.mime,
            type: p.kind,
            secs: p.secs,
            replyTo: p.replyTo,
            whisper: p.whisper,
            expiresAt: p.expiresAt);
      }
      await _load();
      if (!mounted) return;
      setState(() => _pend.remove(p));
      ref.invalidate(conversationsProvider);
    } catch (_) {
      if (mounted) setState(() => p.failed = true);
    }
  }

  Future<void> _send() async {
    final text = _ctrl.text.trim();
    if (text.isEmpty) return;
    final editing = _editing;
    if (editing != null) {
      if (_sending) return;
      await _saveEdit(editing, text);
      return;
    }
    _ctrl.clear();
    _enqueue(_Pend('p${_pendSeq++}', 'text',
        text: text, replyTo: _replyTo?.id, whisper: _whisper));
  }

  Future<void> _sendMedia(Uint8List bytes, String mime, String type,
      {int? secs}) async {
    _enqueue(_Pend('p${_pendSeq++}', type,
        bytes: bytes,
        mime: mime,
        secs: secs,
        replyTo: _replyTo?.id,
        whisper: _whisper));
  }

  Future<void> _pickImage() async {
    try {
      final x = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        imageQuality: 85,
      );
      if (x == null) return;
      final raw = await x.readAsBytes();
      if (raw.length > 8 * 1024 * 1024) {
        _toast('الصورة كبيرة (الحد الأقصى ٨ ميجا)');
        return;
      }
      if (!mounted) return;
      // محرر قبل الإرسال: لا تُرسل الصورة إلا بعد الضغط على «تم».
      final bytes = await openImageEditor(context, raw,
          allowRatio: true,
          allowDraw: true,
          initialBackground: AppStudio.config.value.uiColor('editorBg'),
          initialBlurBackground:
              AppStudio.config.value.flag('editorBlurBgDefault'),
          title: 'تعديل الصورة قبل الإرسال');
      if (bytes == null || !mounted) return;
      if (bytes.length > 8 * 1024 * 1024) {
        _toast('الصورة كبيرة (الحد الأقصى ٨ ميجا)');
        return;
      }
      const mime = 'image/png';
      await _sendMedia(bytes, mime, 'image');
    } catch (_) {
      _toast('تعذّر اختيار الصورة');
    }
  }

  Future<void> _startRecord() async {
    if (_recording || _recBusy) return;
    _recBusy = true;
    _releaseSend = null;
    try {
      if (!await _rec.hasPermission()) {
        _toast('اسمح للتطبيق باستخدام الميكروفون من إعدادات الجهاز');
        return;
      }
      var path = '';
      if (!kIsWeb) {
        final d = await getTemporaryDirectory();
        path = '${d.path}/vm_${DateTime.now().millisecondsSinceEpoch}.m4a';
      }
      await _rec.start(
          RecordConfig(
              encoder: kIsWeb ? AudioEncoder.opus : AudioEncoder.aacLc),
          path: path);
      HapticFeedback.mediumImpact();
      if (!mounted) {
        await _rec.cancel();
        return;
      }
      _recWatch
        ..reset()
        ..start();
      setState(() {
        _recording = true;
        _recSecs = 0;
      });
      // مستوى الصوت الحي لموجة التسجيل.
      _recLevel.value = 0;
      _ampSub?.cancel();
      _ampSub = _rec
          .onAmplitudeChanged(const Duration(milliseconds: 90))
          .listen((a) {
        // dB من -60 (صمت) إلى 0 (أعلى) ← 0..1
        _recLevel.value = ((a.current + 50) / 50).clamp(0.0, 1.0);
      }, onError: (_) {});
      _recTimer?.cancel();
      // العدّاد من ساعة إيقاف فلا ينحرف مع الوقت، ويفحص كل ٢٥٠ مللي ثانية.
      _recTimer = Timer.periodic(const Duration(milliseconds: 250), (_) {
        if (!mounted) return;
        final s = _recWatch.elapsed.inSeconds;
        if (s != _recSecs) {
          setState(() => _recSecs = s);
          if (s % 2 == 1) {
            _typing?.sendBroadcastMessage(
                event: 'rec',
                payload: {'from': ref.read(currentUserProvider).id});
          }
        }
        if (s >= 300) _finishRecord(send: true); // أقصى مدة ٥ دقائق
      });
    } catch (_) {
      _toast('تعذّر بدء التسجيل');
    } finally {
      _recBusy = false;
    }
    final release = _releaseSend;
    if (release != null && mounted) await _finishRecord(send: release);
  }

  Future<void> _finishRecord({required bool send}) async {
    if (!_recording) {
      if (_recBusy) _releaseSend ??= send;
      return;
    }
    if (_recBusy) return;
    _recBusy = true;
    _recTimer?.cancel();
    _ampSub?.cancel();
    _ampSub = null;
    _recWatch.stop();
    // نحسب المدة بدقة (تقريب لأقرب ثانية) من ساعة الإيقاف.
    final secs = (_recWatch.elapsedMilliseconds / 1000).round();
    setState(() => _recording = false);
    String? path;
    try {
      if (!send) {
        await _rec.cancel();
        return;
      }
      path = await _rec.stop();
      if (path == null) return;
      if (secs < 1) {
        _toast('التسجيل قصير جداً');
        return;
      }
      final bytes = await XFile(path).readAsBytes();
      HapticFeedback.lightImpact();
      await _sendMedia(bytes, kIsWeb ? 'audio/webm' : 'audio/mp4', 'audio',
          secs: secs);
    } catch (_) {
      _toast('تعذّر إرسال التسجيل');
    } finally {
      _recBusy = false;
      // لا نترك ملف التسجيل المؤقت على القرص بعد قراءته.
      if (!kIsWeb && path != null) {
        try {
          await File(path).delete();
        } catch (_) {}
      }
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
      // نُشغّل حركة الانكماش أولاً ثم نزيل الرسالة من القائمة.
      setState(() => _goneIds.add(m.id));
      await Future<void>.delayed(const Duration(milliseconds: 310));
      if (!mounted) return;
      setState(() {
        _goneIds.remove(m.id);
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

  // ===================== التثبيت والبحث والردود السريعة =====================
  List<ChatMessage> get _pinned => [
        for (final m in _msgs)
          if (m.pinned) m
      ]..sort((a, b) => b.pinnedAt!.compareTo(a.pinnedAt!));

  Widget _pinnedBar(BuildContext context) {
    final pins = _pinned;
    final i = _pinIdx % pins.length;
    final m = pins[i];
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.surface.withAlpha(235),
      child: InkWell(
        onTap: () {
          _jumpTo(m.id);
          setState(() => _pinIdx = (i + 1) % pins.length);
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: cs.outlineVariant))),
          child: Row(
            children: [
              Icon(Icons.push_pin_rounded, size: 16, color: cs.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(_previewOf(m),
                    maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              if (pins.length > 1)
                Text(toArabicDigits('${i + 1}/${pins.length}'),
                    style: TextStyle(fontSize: 12, color: context.muted)),
            ],
          ),
        ),
      ),
    );
  }

  // ignore: unused_element
  Future<void> _togglePin(ChatMessage m) async {
    try {
      await ref.read(socialRepositoryProvider).pinMessage(m.id, !m.pinned);
      await _refreshOnly();
    } catch (_) {
      _toast('تعذّر التثبيت. تأكد من تشغيل update35.sql');
    }
  }

  Future<void> _shareImage(ChatMessage m) async {
    final url = m.mediaUrl;
    if (url == null || kIsWeb) return;
    try {
      final r = await http.get(Uri.parse(url));
      final d = await getTemporaryDirectory();
      final f = '${d.path}/nadim_${DateTime.now().millisecondsSinceEpoch}.jpg';
      await XFile.fromData(r.bodyBytes, mimeType: 'image/jpeg').saveTo(f);
      await Share.shareXFiles([XFile(f)]);
    } catch (_) {
      _toast('تعذّر حفظ الصورة');
    }
  }

  Future<void> _shareAudio(ChatMessage m) async {
    final url = m.mediaUrl;
    if (url == null || kIsWeb) {
      _toast('الحفظ غير متاح على الويب');
      return;
    }
    try {
      final f = await VoiceCache.file(url);
      if (f == null) throw Exception('download failed');
      await Share.shareXFiles([XFile(f.path, mimeType: 'audio/mp4')]);
    } catch (_) {
      _toast('تعذّر حفظ الرسالة الصوتية');
    }
  }

  Future<void> _loadQuick() async {
    try {
      final p = await SharedPreferences.getInstance();
      final l = p.getStringList('quick_replies');
      if (mounted) setState(() => _quick = l ?? _defaultQuick);
    } catch (_) {
      _quick = _defaultQuick;
    }
  }

  Future<void> _saveQuick(List<String> l) async {
    setState(() => _quick = l);
    try {
      await (await SharedPreferences.getInstance())
          .setStringList('quick_replies', l);
    } catch (_) {}
  }

  Future<void> _quickSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => SafeArea(
          child: Padding(
            padding: EdgeInsets.only(
                bottom: MediaQuery.of(ctx).viewInsets.bottom),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('ردود سريعة',
                    style: ctx.textStyles.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w900)),
                const SizedBox(height: 4),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final q in _quick)
                        ListTile(
                          title: Text(q),
                          onTap: () {
                            Navigator.pop(ctx);
                            _ctrl.text = q;
                            _ctrl.selection =
                                TextSelection.collapsed(offset: q.length);
                            _focus.requestFocus();
                          },
                          trailing: IconButton(
                            icon: const Icon(Icons.close_rounded, size: 20),
                            onPressed: () {
                              _saveQuick([
                                for (final x in _quick)
                                  if (x != q) x
                              ]);
                              setS(() {});
                            },
                          ),
                        ),
                    ],
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.add_rounded),
                  title: const Text('إضافة رد سريع'),
                  onTap: () async {
                    final c = TextEditingController();
                    final t = await showDialog<String>(
                      context: ctx,
                      builder: (dctx) => AlertDialog(
                        title: const Text('رد سريع جديد'),
                        content: TextField(
                            controller: c, autofocus: true, maxLength: 80),
                        actions: [
                          TextButton(
                              onPressed: () => Navigator.pop(dctx),
                              child: const Text('إلغاء')),
                          FilledButton(
                              onPressed: () =>
                                  Navigator.pop(dctx, c.text.trim()),
                              child: const Text('حفظ')),
                        ],
                      ),
                    );
                    if (t == null || t.isEmpty) return;
                    _saveQuick([..._quick, t]);
                    setS(() {});
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _searchSheet() async {
    final q = TextEditingController();
    var kind = 'all';
    final id = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) {
          final term = q.text.trim().toLowerCase();
          final res = [
            for (final m in _msgs.reversed)
              if (!m.whisper &&
                  switch (kind) {
                    'img' => m.isImage,
                    'aud' => m.isAudio,
                    'link' => firstUrlIn(m.text) != null,
                    _ => true,
                  } &&
                  (term.isEmpty
                      ? kind != 'all'
                      : m.text.toLowerCase().contains(term)))
                m
          ];
          return SafeArea(
            child: SizedBox(
              height: MediaQuery.of(ctx).size.height * 0.7,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                    16, 0, 16, MediaQuery.of(ctx).viewInsets.bottom),
                child: Column(
                  children: [
                    TextField(
                      controller: q,
                      autofocus: true,
                      onChanged: (_) => setS(() {}),
                      decoration: const InputDecoration(
                          prefixIcon: Icon(Icons.search_rounded),
                          hintText: 'ابحث في المحادثة'),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 40,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          for (final e in const {
                            'all': 'الكل',
                            'img': 'صور',
                            'aud': 'صوت',
                            'link': 'روابط',
                          }.entries)
                            Padding(
                              padding:
                                  const EdgeInsetsDirectional.only(end: 8),
                              child: ChoiceChip(
                                label: Text(e.value),
                                selected: kind == e.key,
                                onSelected: (_) => setS(() => kind = e.key),
                              ),
                            ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: res.isEmpty
                          ? Center(
                              child: Text(
                                  term.isEmpty && kind == 'all'
                                      ? 'اكتب للبحث'
                                      : 'لا توجد نتائج',
                                  style: TextStyle(color: ctx.muted)))
                          : ListView.builder(
                              itemCount: res.length,
                              itemBuilder: (_, i) {
                                final m = res[i];
                                return ListTile(
                                  leading: Icon(m.isImage
                                      ? Icons.image_outlined
                                      : m.isAudio
                                          ? Icons.mic_none_rounded
                                          : Icons.chat_bubble_outline_rounded),
                                  title: Text(_previewOf(m),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis),
                                  subtitle: Text(
                                      '${_nameOf(m)} · ${_dayLabel(m.createdAt)}'),
                                  onTap: () => Navigator.pop(ctx, m.id),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
    if (id != null) await _jumpTo(id);
  }

  String _ttlLabel(Duration d) => d.inDays >= 7
      ? 'أسبوع'
      : d.inDays >= 1
          ? 'يوم'
          : d.inHours >= 1
              ? 'ساعة'
              : 'دقيقة';

  Future<void> _sendOptions() async {
    final act = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.timer_outlined),
              title: const Text('رسالة مؤقتة'),
              subtitle: Text(_ttl == null
                  ? 'تختفي بعد مدة تختارها'
                  : 'تختفي بعد ${_ttlLabel(_ttl!)}'),
              onTap: () => Navigator.pop(ctx, 'ttl'),
            ),
            ListTile(
              leading: const Icon(Icons.bolt_rounded),
              title: const Text('ردود سريعة'),
              onTap: () => Navigator.pop(ctx, 'quick'),
            ),
            if (_ttl != null)
              ListTile(
                leading: const Icon(Icons.clear_rounded),
                title: const Text('إلغاء الخيارات'),
                onTap: () => Navigator.pop(ctx, 'clear'),
              ),
          ],
        ),
      ),
    );
    if (!mounted || act == null) return;
    switch (act) {
      case 'clear':
        setState(() {
          _ttl = null;
        });
      case 'quick':
        await _quickSheet();
      case 'ttl':
        final d = await showModalBottomSheet<Duration>(
          context: context,
          showDragHandle: true,
          builder: (ctx) => SafeArea(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              for (final e in const {
                'دقيقة': Duration(minutes: 1),
                'ساعة': Duration(hours: 1),
                'يوم': Duration(days: 1),
                'أسبوع': Duration(days: 7),
              }.entries)
                ListTile(
                  leading: const Icon(Icons.timer_outlined),
                  title: Text('تختفي بعد ${e.key}'),
                  onTap: () => Navigator.pop(ctx, e.value),
                ),
            ]),
          ),
        );
        if (d != null && mounted) setState(() => _ttl = d);
    }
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
      if (m.text.isNotEmpty && !m.whisper)
        OptionItem(Icons.copy_rounded, 'نسخ', () {
          Clipboard.setData(ClipboardData(text: m.text));
          _toast('تم نسخ الرسالة');
        }),
      if (!m.whisper)
        OptionItem(Icons.add_reaction_outlined, 'تفاعل', () => _pickReaction(m)),
      if (m.mine && !m.hasMedia && !m.whisper) ...[
        OptionItem(Icons.refresh_rounded, 'إعادة إرسال', () => _resend(m)),
        OptionItem(Icons.edit_outlined, 'تعديل', () => _startEdit(m)),
      ],
      if (!m.whisper) ...[
        if (m.isImage)
          OptionItem(Icons.ios_share_rounded, 'حفظ / مشاركة', () => _shareImage(m)),
        if (m.isAudio)
          OptionItem(Icons.download_rounded, 'حفظ / مشاركة الصوت', () => _shareAudio(m)),
      ],
      if (m.mine)
        OptionItem(Icons.delete_outline_rounded, 'حذف', () => _delete(m),
            danger: true),
    ];
    if (items.isEmpty) {
      img?.dispose();
      return;
    }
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

  Future<void> _onMenu(String v) async {
    switch (v) {
      case 'bg':
        await _changeBg();
      case 'theme':
        await showChatThemeSheet(context,
            current: _themeId, onPick: _pickTheme);
      case 'archive':
        await ChatArchive.archive(widget.user.id);
        if (!mounted) return;
        ref.invalidate(conversationsProvider);
        Navigator.of(context).pop();
      case 'block':
        final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text('حظر ${widget.user.name}؟'),
            content: const Text('لن يتمكن من مراسلتك، ويمكنك إلغاء الحظر لاحقًا.'),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('إلغاء')),
              TextButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('حظر')),
            ],
          ),
        );
        if (ok != true) return;
        try {
          await ref.read(profileRepositoryProvider).blockUser(widget.user.id);
          if (!mounted) return;
          ref.invalidate(conversationsProvider);
          Navigator.of(context).pop();
        } catch (_) {
          _toast('تعذّر الحظر');
        }
    }
  }

  @override
  Widget build(BuildContext context) => StudioBuilder(builder: _page);

  Widget _page(BuildContext context, AppCfg cfg) {
    final b = Theme.of(context).brightness;
    final pad = cfg.dbl('chListPad');
    final me = ref.watch(currentUserProvider);
    final th = ChatTheme.byId(_themeId);
    final dark = b == Brightness.dark;
    return Scaffold(
      backgroundColor: !th.isDefault
          ? th.bg(dark)
          : (cfg.hasModeColor('chBg', dark)
              ? cfg.modeColor(
                  'chBg', b, Theme.of(context).scaffoldBackgroundColor)
              : null),
      appBar: AppBar(
        // الصورة والاسم يلتصقان بالسهم؛ الإعدادات والاتصال في الزاوية الأخرى.
        // دردشة بوح: شريط متدرّج مميز أسفل الشريط العلوي
        bottom: _msgs.any((m) => m.bawh)
            ? const PreferredSize(
                preferredSize: Size.fromHeight(3),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                        colors: [Color(0xFFFF6FA5), Color(0xFFFFB36B)]),
                  ),
                  child: SizedBox(height: 3, width: double.infinity),
                ),
              )
            : null,
        centerTitle: false,
        titleSpacing: 0,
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
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => openUserProfile(context, widget.user),
                child: Text(widget.user.name, overflow: TextOverflow.ellipsis),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'بحث في المحادثة',
            icon: const Icon(Icons.search_rounded),
            onPressed: _searchSheet,
          ),
          IconButton(
            tooltip: 'اتصال صوتي',
            icon: const Icon(Icons.call_outlined),
            onPressed: () => _toast('الاتصال الصوتي: قريباً في المرحلة القادمة'),
          ),
          PopupMenuButton<String>(
            tooltip: 'إعدادات المحادثة',
            icon: const Icon(Icons.more_vert_rounded),
            onSelected: _onMenu,
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'bg', child: Text('تغيير الخلفية')),
              PopupMenuItem(value: 'theme', child: Text('ثيم المحادثة')),
              PopupMenuItem(value: 'archive', child: Text('أرشفة المحادثة')),
              PopupMenuItem(value: 'block', child: Text('حظر')),
            ],
          ),
        ],
      ),
      body: Stack(
        children: [
          if (_bgBytes != null)
            Positioned.fill(
              child: Stack(fit: StackFit.expand, children: [
                Image.memory(_bgBytes!, fit: BoxFit.cover, gaplessPlayback: true),
                ColoredBox(color: Colors.black.withAlpha(dark ? 90 : 25)),
              ]),
            ),
          if (!th.isDefault)
            Positioned.fill(
                child: ChatBackdrop(themeId: _themeId, accent: th.accent)),
          Column(
        children: [
          if (_pinned.isNotEmpty) _pinnedBar(context),
          Expanded(
            child: Stack(children: [
            Positioned.fill(
            child: _loading
                ? const Center(child: LoadingBadge())
                : _all.isEmpty
                    ? chatHint(context, cfg.str('chEmptyText'))
                    : NotificationListener<ScrollMetricsNotification>(
                        onNotification: (n) {
                          // تغيّر أبعاد المحتوى (صور/كيبورد): نبقى في الأسفل
                          // فقط إن لم يكن المستخدم يتصفح الرسائل القديمة.
                          if (n.depth == 0 &&
                              _stick &&
                              !_userScrolling &&
                              n.metrics.extentAfter > 0.5) {
                            _toBottom();
                          }
                          return false;
                        },
                        child: NotificationListener<ScrollNotification>(
                          onNotification: (n) {
                            if (n.depth != 0) return false;
                            if (n is UserScrollNotification) {
                              // بدء السحب يلغي الالتصاق بالأسفل فوراً، وإلا كانت
                              // الشاشة تُعاد للأسفل مع كل تغيّر في الأبعاد أثناء التمرير.
                              _userScrolling =
                                  n.direction != ScrollDirection.idle;
                              _stick = _userScrolling
                                  ? false
                                  : n.metrics.extentAfter < 80;
                            }
                            if (n is ScrollUpdateNotification &&
                                _userScrolling &&
                                n.metrics.extentBefore < 600) {
                              _loadOlder();
                            }
                            if (n is ScrollUpdateNotification ||
                                n is ScrollEndNotification) {
                              if (!_userScrolling) {
                                _stick = n.metrics.extentAfter < 80;
                              }
                              final down = n.metrics.extentAfter > 240;
                              if (down != _showDown) {
                                setState(() => _showDown = down);
                              }
                            }
                            return false;
                          },
                          child: ListView.builder(
                        controller: _scroll,
                        padding: EdgeInsets.fromLTRB(pad, pad, pad, pad + 20),
                        itemCount: _all.length,
                        // تتبّع كل رسالة بمفتاحها حتى لا يقفز الموضع عند إضافة
                        // الرسائل الأقدم في الأعلى.
                        findChildIndexCallback: (key) {
                          if (key is! ValueKey<String>) return null;
                          final i = _all.indexWhere(
                              (m) => 'row-${m.id}' == key.value);
                          return i < 0 ? null : i;
                        },
                        itemBuilder: (context, i) {
                          final all = _all;
                          final m = all[i];
                          if (m.bawh) {
                            return KeyedSubtree(
                              key: ValueKey<String>('row-${m.id}'),
                              child: _BawhCard(
                                  text: m.text,
                                  time: m.createdAt,
                                  peerId: widget.user.id),
                            );
                          }
                          final pend = _pendOf(m.id);
                          final isPend = pend != null;
                          final myId = ref.read(currentUserProvider).id;
                          final rs = _reacts[m.id] ?? const <MessageReaction>[];
                          final newDay = i == 0 ||
                              _dayLabel(all[i - 1].createdAt) !=
                                  _dayLabel(m.createdAt);
                          // الصورة تظهر مع كل رسالة، لي وللطرف الآخر.
                          final bubble = ChatBubble(
                            mine: m.mine,
                            text: m.text,
                            time: m.createdAt,
                            quote: _quoteFor(m),
                            readState: !m.mine
                                ? ChatReadState.none
                                : pend != null
                                    ? (pend.failed
                                        ? ChatReadState.failed
                                        : ChatReadState.sending)
                                    : (m.isRead
                                    ? ChatReadState.read
                                    : ChatReadState.sent),
                            avatar: UserAvatar(
                                user: m.mine ? me : widget.user,
                                radius: 14,
                                openProfile: true),
                            onReply: (m.whisper || isPend) ? null : () => _startReply(m),
                            edited: m.editedAt != null,
                            mediaUrl: m.mediaUrl,
                            localImage: pend != null && pend.kind == 'image' ? pend.bytes : null,
                            localAudio: pend != null && pend.kind == 'audio' ? pend.bytes : null,
                            pending: pend != null && !pend.failed,
                            onRetry: pend != null ? () => _deliver(pend) : null,
                            mediaType: m.mediaType,
                            mediaSecs: m.mediaSecs,
                            reactions: [for (final r in rs) r.reaction],
                            myReaction: rs
                                .where((r) => r.userId == myId)
                                .map((r) => r.reaction)
                                .firstOrNull,
                            onDoubleTap: (m.whisper || isPend) ? null : () => _react(m, 'heart'),
                            onQuoteTap: m.replyToId == null
                                ? null
                                : () => _jumpTo(m.replyToId),
                            highlight: _flash == m.id,
                            expiresAt: m.expiresAt,
                            pinned: m.pinned,
                            animateIn: DateTime.now()
                                    .difference(m.createdAt)
                                    .inSeconds <
                                3,
                            metaVisible: _timeFor == m.id,
                            onTap: () => setState(
                                () => _timeFor = _timeFor == m.id ? null : m.id),
                            whisper: m.whisper,
                            whisperGone: m.whisperGone,
                            whisperRevealed: _revealed == m.id,
                            mineBgOverride: th.isDefault ? null : th.accent,
                            otherBgOverride:
                                th.isDefault ? null : th.otherBg(dark),
                            otherFgOverride:
                                th.isDefault ? null : th.otherFg(dark),
                            bubbleKey: _tileKey(m.id),
                            onLongPressStart: (d) {
                              if (isPend) return;
                              if (m.whisper && !m.mine && !m.whisperGone) {
                                HapticFeedback.selectionClick();
                                setState(() => _revealed = m.id);
                                return;
                              }
                              _optDown = true;
                              _optPos = d.globalPosition;
                              _openOptions(m, start: d.globalPosition);
                            },
                            onLongPressMoveUpdate: (d) {
                              _optPos = d.globalPosition;
                              _opt?.move(d.globalPosition);
                            },
                            onLongPressEnd: (d) {
                              if (isPend) return;
                              if (_revealed == m.id) {
                                _endWhisper(m);
                                return;
                              }
                              _optEnd(d);
                            },
                            onLongPressCancel: () {
                              if (_revealed == m.id) {
                                _endWhisper(m);
                                return;
                              }
                              _optDown = false;
                              if (_opt?.dragging ?? false) _optClose();
                            },
                          );
                          final gone = _goneIds.contains(m.id);
                          final rowKey = ValueKey<String>('row-${m.id}');
                          if (!newDay) {
                            return KeyedSubtree(
                                key: rowKey,
                                child: gone
                                    ? CollapseOut(child: bubble)
                                    : bubble);
                          }
                          final col = Column(
                            children: [
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 10),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurface
                                        .withAlpha(18),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(_dayLabel(m.createdAt),
                                      style: TextStyle(
                                          fontSize: 12,
                                          color: context.muted)),
                                ),
                              ),
                              bubble,
                            ],
                          );
                          return KeyedSubtree(
                              key: rowKey,
                              child: gone ? CollapseOut(child: col) : col);
                        },
                          ),
                        ),
                      ),
            ),
            if (_loadingOlder)
              const Positioned(
                top: 8,
                left: 0,
                right: 0,
                child: Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.4),
                  ),
                ),
              ),
            PositionedDirectional(
              end: 14,
              bottom: 12,
              child: Builder(builder: (_) {
                // عند القرب من آخر الرسائل نصفّر العدّاد.
                if (!_showDown) _seenCount = _all.length;
                final unread = _all
                    .skip(math.min(_seenCount, _all.length))
                    .where((m) => !m.mine)
                    .length;
                return ScrollDownButton(
                  visible: _showDown,
                  unread: unread,
                  onTap: () {
                    if (!_scroll.hasClients) return;
                    _scroll.animateTo(_scroll.position.maxScrollExtent,
                        duration: const Duration(milliseconds: 420),
                        curve: Curves.easeOutCubic);
                  },
                );
              }),
            ),
            ]),
          ),
          ChatPresenceIndicator(
            recording: _otherRecording,
            typing: _otherTyping && cfg.flag('chShowTyping'),
          ),
          if (_ttl != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              child: Row(
                children: [
                  Icon(Icons.timer_outlined,
                      size: 14,
                      color: context.muted),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      [
                        if (_ttl != null) 'مؤقتة: تختفي بعد ${_ttlLabel(_ttl!)}',
                      ].join(' · '),
                      style: TextStyle(fontSize: 12, color: context.muted),
                    ),
                  ),
                  GestureDetector(
                    onTap: () => setState(() {
                      _ttl = null;
                    }),
                    child: Icon(Icons.close_rounded,
                        size: 16, color: context.muted),
                  ),
                ],
              ),
            ),
          if (_editing != null)
            ReplyBar(
              name: _nameOf(_editing!),
              title: 'تعديل الرسالة',
              text: _previewOf(_editing!),
              onClose: _cancelCompose,
            )
          else if (_replyTo != null)
            ReplyBar(
              name: _nameOf(_replyTo!),
              text: _previewOf(_replyTo!),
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
              whisper: _whisper,
              onToggleWhisper: () => setState(() => _whisper = !_whisper),
              accent: th.isDefault ? null : th.accent,
              onPickImage: _pickImage,
              onOptions: _sendOptions,
              optionsActive: _ttl != null,
              onStartRecord: () {
                if (_recording || _recBusy) return;
                _holdRec = true;
                _startRecord();
              },
              holding: _holdRec,
              editing: _editing != null,
              // رفع الإصبع/الإلغاء بالسحب لا أثر لهما بعد قفل التسجيل.
              onHoldEnd: (send) {
                if (_holdRec) _finishRecord(send: send);
              },
              onLockRecord: () {
                if (!_holdRec) return;
                HapticFeedback.mediumImpact();
                setState(() => _holdRec = false);
              },
              onMicTap: () => _recording
                  ? _finishRecord(send: false)
                  : _toast('اضغط مطوّلاً للتسجيل، وارفع إصبعك للإرسال'),
              recording: _recording,
              recordSecs: _recSecs,
              recordLevel: _recLevel,
              onCancelRecord: () => _finishRecord(send: false),
              onSendRecord: () => _finishRecord(send: true),
            ),
          ),
        ],
      ),
        ],
      ),
    );
  }
}


/// رسالة افتتاح دردشة «بوح»: بطاقة مميّزة من المنصة وسط الشاشة.
class _BawhCard extends StatefulWidget {
  const _BawhCard(
      {required this.text, required this.time, required this.peerId});

  final String text;
  final DateTime time;
  final String peerId;

  @override
  State<_BawhCard> createState() => _BawhCardState();
}

class _BawhCardState extends State<_BawhCard> {
  String _alias = '';
  String _bio = '';

  @override
  void initState() {
    super.initState();
    _loadPeer();
  }

  /// الاسم المستعار والنبذة في بوح: يراها فقط من تطابق معه.
  Future<void> _loadPeer() async {
    try {
      final r = await Supabase.instance.client
          .rpc('bawh_peer', params: {'p_other': widget.peerId});
      if (r is List && r.isNotEmpty && mounted) {
        final m = r.first as Map;
        setState(() {
          _alias = (m['alias'] as String?) ?? '';
          _bio = (m['bio'] as String?) ?? '';
        });
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final text = widget.text;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: const LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [Color(0xFFFF6FA5), Color(0xFFFFB36B)],
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFFFF6FA5).withAlpha(70),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const BawhLogo(size: 44),
            const SizedBox(height: 8),
            const Text(
              'منصة بوح',
              style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 16),
            ),
            const SizedBox(height: 8),
            Text(
              text.replaceFirst('💌 بوح: ', ''),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, height: 1.5),
            ),
            if (_alias.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(_alias,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 15)),
            ],
            if (_bio.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(_bio,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, height: 1.5)),
            ],
            const SizedBox(height: 6),
            const Text(
              'ابدآ الحديث بكل راحة، فكلاكما أراد هذا.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white70, fontSize: 12.5),
            ),
          ],
        ),
      ),
    );
  }
}
