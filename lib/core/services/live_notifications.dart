import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../app_studio.dart';
import '../../data/models/app_notification.dart';
import '../../data/models/app_user.dart';
import '../../data/providers.dart';
import '../config/supabase_config.dart';
import '../widgets/drop.dart';
import 'sound_service.dart';

final rootMessengerKey = GlobalKey<ScaffoldMessengerState>();

/// يستمع للإشعارات الجديدة لحظياً، ويعرض تنبيهاً أعلى الشاشة.
class LiveNotifications extends ConsumerStatefulWidget {
  const LiveNotifications({super.key, required this.child});

  final Widget child;

  /// يعرض لافتة إشعار الآن بإعدادات الاستوديو (لافتة + صوت + اهتزاز).
  /// يستعملها زر «جرّب الإشعار» في الاستوديو، وتصلح لأي إشعار محلي.
  static void show(String text, {NotificationType? type}) =>
      _LiveNotificationsState._active?._display(text, type);

  /// صوت الإشعار حسب النوع: صوت النوع إن خُصّص، وإلا الصوت الافتراضي.
  static String soundFor(AppCfg c, NotificationType? type) {
    if (!c.flag('nfSoundOn')) return 'none';
    final own = type == null ? 'default' : c.str('nfSound_${type.name}');
    return own == 'default' ? c.str('nfSound') : own;
  }

  @override
  ConsumerState<LiveNotifications> createState() => _LiveNotificationsState();
}

class _LiveNotificationsState extends ConsumerState<LiveNotifications> {
  RealtimeChannel? _channel;
  RealtimeChannel? _msgChannel;
  String? _banner;
  NotificationType? _bannerType;
  int _bannerId = 0;

  static _LiveNotificationsState? _active;

  /// صوت واهتزاز + لافتة، كلها حسب الاستوديو.
  void _display(String text, NotificationType? type) {
    if (!mounted) return;
    final c = AppStudio.config.value;
    AppSounds.play(LiveNotifications.soundFor(c, type),
        volume: c.dbl('nfVolume'));
    if (c.flag('nfHaptic')) HapticFeedback.mediumImpact();
    if (!c.flag('nfEnabled')) return;
    setState(() {
      _bannerId++;
      _banner = text;
      _bannerType = type;
    });
  }

  @override
  void initState() {
    super.initState();
    _active = this;
    if (!SupabaseConfig.isConfigured) return;
    ref.listenManual<AppUser>(
      currentUserProvider,
      (_, me) => _subscribe(me.id),
      fireImmediately: true,
    );
  }

  void _subscribe(String uid) {
    final sb = Supabase.instance.client;
    for (final old in [_channel, _msgChannel]) {
      if (old != null) sb.removeChannel(old);
    }
    _channel = null;
    _msgChannel = null;
    if (uid.isEmpty) return;
    _channel = sb
        .channel('notifications-$uid')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'notifications',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: uid,
          ),
          callback: (payload) => _onInsert(payload.newRecord),
        )
        .subscribe();
    // الرسائل الجديدة: تحديث عدّاد الرسائل فقط (بدون إشعار)
    _msgChannel = sb
        .channel('messages-badge-$uid')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'receiver_id',
            value: uid,
          ),
          callback: (p) {
            if (!mounted) return;
            ref.invalidate(conversationsProvider);
            // رسالة افتتاح بوح لها إشعار التطابق الخاص بها: بلا صوت رسالة عادي
            if ('${p.newRecord['text']}'.startsWith('bawh:')) return;
            final c = AppStudio.config.value;
            if (c.flag('msgSoundOn')) {
              AppSounds.play(c.str('msgInSound'), volume: c.dbl('msgVolume'));
            }
          },
        )
        .subscribe();
  }

  Future<void> _onInsert(Map<String, dynamic> rec) async {
    if (!mounted) return;
    ref.invalidate(notificationsProvider);

    var name = 'شخص ما';
    try {
      final p = await Supabase.instance.client
          .from('profiles')
          .select('name')
          .eq('id', rec['actor_id'] as String)
          .maybeSingle();
      if (p != null) name = p['name'] as String;
    } catch (_) {}
    var female = false;
    try {
      final g = await Supabase.instance.client.rpc('visible_genders', params: {
        'ids': [rec['actor_id']]
      });
      female = (g as List).any((e) => e['gender'] == 'female');
    } catch (_) {}
    if (!mounted) return;

    final type = notificationTypeFrom(rec['type']);
    _display(notificationSentence(type, name, female: female), type);
  }

  @override
  void dispose() {
    if (_active == this) _active = null;
    if (SupabaseConfig.isConfigured) {
      for (final ch in [_channel, _msgChannel]) {
        if (ch != null) Supabase.instance.client.removeChannel(ch);
      }
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          if (_banner != null)
            DropBanner(
              key: ValueKey(_bannerId),
              text: _banner!,
              type: _bannerType,
              onDone: () => setState(() => _banner = null),
            ),
        ],
      );
}
