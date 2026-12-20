import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/utils/keywords.dart';
import '../../core/utils/time_ago.dart';
import '../models/app_notification.dart';
import '../models/app_user.dart';
import '../models/chat_message.dart';
import '../models/community.dart';
import '../models/community_group.dart';
import '../models/group_hit.dart';
import '../models/group_post.dart';
import '../models/keyword_hit.dart';
import '../models/conversation.dart';
import '../models/post.dart';
import '../models/post_comment.dart';
import '../models/profile_data.dart';
import '../models/story.dart';
import '../models/trending_topic.dart';
import '../repositories/repositories.dart';

SupabaseClient get _sb => Supabase.instance.client;

const _defaultColor = 0xFF6A3DF0;
const _profileCols = 'id,name,handle,color_value,bio,profile_avatars(url)';

String? _nz(Object? v) => v is String && v.isNotEmpty ? v : null;

/// نتيجة تضمين جدول صور (كائن أو قائمة) → الرابط.
String? _embedUrl(Object? v) {
  if (v is Map) return _nz(v['url']);
  if (v is List && v.isNotEmpty && v.first is Map) {
    return _nz((v.first as Map)['url']);
  }
  return null;
}

int _int(Object? v, [int d = 0]) => v is num ? v.toInt() : d;

DateTime _time(Object? v) => DateTime.parse(v as String).toLocal();

AppUser _user(Map<String, dynamic> m) => AppUser(
      id: m['id'] as String,
      name: (m['name'] as String?) ?? 'مستخدم',
      handle: (m['handle'] as String?) ?? '',
      colorValue: _int(m['color_value'], _defaultColor),
      bio: (m['bio'] as String?) ?? '',
      avatarUrl: _nz(m['avatar_url']) ?? _embedUrl(m['profile_avatars']),
    );

String? get _myId => _sb.auth.currentUser?.id;

/// معرّفات الحسابات الموقوفة مؤقتاً من بين [ids] (تفشل بصمت إن لم يُنفَّذ update40.sql).
Future<Set<String>> _inactiveIds(Iterable<String> ids) async {
  final list = ids.toSet().toList();
  if (list.isEmpty) return {};
  try {
    final rows = await _sb
        .from('profiles')
        .select('id')
        .filter('id', 'in', '(${list.join(',')})')
        .gt('deactivated_until', DateTime.now().toUtc().toIso8601String());
    return {for (final r in rows) r['id'] as String};
  } catch (_) {
    return {};
  }
}

Future<List<AppUser>> _dropInactive(List<AppUser> users) async {
  final off = await _inactiveIds(users.map((u) => u.id));
  return off.isEmpty ? users : [for (final u in users) if (!off.contains(u.id)) u];
}

AppUser _asInactive(AppUser u) => AppUser(
    id: u.id, name: 'حساب غير نشط', handle: '', colorValue: u.colorValue, inactive: true);

class SupabaseUserRepository implements UserRepository {
  @override
  AppUser get currentUser {
    final u = _sb.auth.currentUser;
    final meta = u?.userMetadata ?? const <String, dynamic>{};
    return AppUser(
      id: u?.id ?? '',
      name: (meta['name'] as String?) ?? 'مستخدم',
      handle: (meta['handle'] as String?) ??
          (u?.email?.split('@').first ?? 'user'),
      colorValue: _int(meta['color'], _defaultColor),
      avatarUrl: _nz(meta['avatar']),
    );
  }

  @override
  Future<List<AppUser>> suggestedUsers() async {
    final rows = await _sb
        .from('profiles')
        .select(_profileCols)
        .neq('id', _myId ?? '')
        .limit(30);
    return _dropInactive(rows.map(_user).toList());
  }
}

Map<String, int> _reactionCounts(Object? raw) {
  if (raw is! Map) return const {};
  return {
    for (final e in raw.entries)
      if (_int(e.value) > 0) e.key.toString(): _int(e.value),
  };
}

Post _postFromFeed(Map<String, dynamic> r) => Post(
      id: r['id'] as String,
      author: AppUser(
        id: r['author_id'] as String,
        name: (r['author_name'] as String?) ?? 'مستخدم',
        handle: (r['author_handle'] as String?) ?? '',
        colorValue: _int(r['author_color'], _defaultColor),
        avatarUrl: _nz(r['author_avatar']),
      ),
      text: r['text'] as String,
      createdAt: _time(r['created_at']),
      likes: _int(r['like_count']),
      comments: _int(r['comment_count']),
      myReaction: (r['my_reaction'] as String?) ??
          (r['liked_by_me'] == true ? 'heart' : null),
      myLevel: _int(r['my_level'], 1).clamp(1, 3).toInt(),
      reactions: _reactionCounts(r['reaction_counts']),
      imageUrl: r['image_url'] as String?,
      imageRatio: (r['image_ratio'] as String?) ?? 'auto',
      visibility: (r['visibility'] as String?) ?? 'public',
    );

class SupabasePostRepository implements PostRepository {
  @override
  Future<void> deletePost(String id) async {
    await Supabase.instance.client.from('posts').delete().eq('id', id);
  }

  @override
  Future<void> setVisibility(String id, String visibility) async {
    await _sb.from('posts').update({'visibility': visibility}).eq('id', id);
  }

  @override
  Future<void> reportPost(String id, String reason) async {
    await _sb.from('post_reports').insert({'post_id': id, 'reason': reason});
  }

  SupabasePostRepository({required this.me});

  final AppUser me;

  @override
  Future<List<Post>> fetchFeed() async {
    // الرئيسية: منشورات من أتابعهم وأصدقائي ومنشوراتي فقط (لا منشورات عامة).
    final myId = _myId;
    if (myId == null) return const [];
    final ids = <String>{myId};
    final following =
        await _sb.from('follows').select('following_id').eq('follower_id', myId);
    for (final r in following) {
      ids.add(r['following_id'] as String);
    }
    final friends = await _sb
        .from('friendships')
        .select('requester_id,addressee_id')
        .eq('status', 'accepted');
    for (final r in friends) {
      final a = r['requester_id'] as String;
      final b = r['addressee_id'] as String;
      ids.add(a == myId ? b : a);
    }
    final rows = await _sb
        .from('posts_feed')
        .select()
        .inFilter('author_id', ids.toList())
        .order('created_at', ascending: false)
        .limit(50);
    return rows.map(_postFromFeed).toList();
  }

  @override
  Future<Post> create(String text,
      {String visibility = 'public',
      String? imageUrl,
      String imageRatio = 'auto'}) async {
    final row = await _sb
        .from('posts')
        .insert({
          'text': text,
          'visibility': visibility,
          if (imageUrl != null) 'image_url': imageUrl,
          if (imageUrl != null) 'image_ratio': imageRatio,
        })
        .select('id,created_at')
        .single();
    return Post(
      id: row['id'] as String,
      author: me,
      text: text,
      createdAt: _time(row['created_at']),
      imageUrl: imageUrl,
      imageRatio: imageRatio,
      visibility: visibility,
    );
  }

  @override
  Future<List<TrendingTopic>> trendingTopics() async => const [];
}

class SupabaseChatRepository implements ChatRepository {
  @override
  Future<List<Conversation>> fetchConversations() async {
    final me = _myId;
    if (me == null) return const [];
    // media_type يوجد بعد update31؛ إن لم يُنفَّذ نرجع للأعمدة الأساسية.
    Future<List<dynamic>> load(String media) => _sb
        .from('messages')
        .select('id,text,created_at,sender_id,receiver_id,read_at,$media'
            'sender:profiles!sender_id($_profileCols),'
            'receiver:profiles!receiver_id($_profileCols)')
        .or('sender_id.eq.$me,receiver_id.eq.$me')
        .order('created_at', ascending: false)
        .limit(300);
    List<dynamic> rows;
    try {
      rows = await load('media_type,whisper,');
    } catch (_) {
      rows = await load('');
    }

    final last = <String, Conversation>{};
    final unread = <String, int>{};
    for (final r in rows) {
      final mine = r['sender_id'] == me;
      final otherRow = (mine ? r['receiver'] : r['sender']) as Map<String, dynamic>?;
      if (otherRow == null) continue;
      final other = _user(otherRow);
      if (!mine && r['read_at'] == null) {
        unread[other.id] = (unread[other.id] ?? 0) + 1;
      }
      last.putIfAbsent(
        other.id,
        () => Conversation(
          id: other.id,
          user: other,
          lastMessage: '${mine ? 'أنت: ' : ''}${r['whisper'] == true ? '🤫 رسالة همس' : switch (r['media_type']) {
            'image' => '📷 صورة',
            'audio' => '🎤 رسالة صوتية',
            _ => bawhLabel(r['text'] as String),
          }}',
          time: timeAgoAr(_time(r['created_at'])),
        ),
      );
    }
    final off = await _inactiveIds(last.keys);
    return [
      for (final c in last.values)
        Conversation(
          id: c.id,
          user: off.contains(c.id) ? _asInactive(c.user) : c.user,
          lastMessage: c.lastMessage,
          time: c.time,
          unread: unread[c.id] ?? 0,
        ),
    ];
  }
}

class SupabaseNotificationRepository implements NotificationRepository {
  @override
  Future<void> deleteNotification(String id) async {
    await _sb.from('notifications').delete().eq('id', id);
  }

  @override
  Future<void> clearNotifications() async {
    final me = _myId;
    if (me == null) return;
    await _sb.from('notifications').delete().eq('user_id', me);
  }

  @override
  Future<List<AppNotification>> fetchNotifications() async {
    final rows = await _sb
        .from('notifications')
        .select('id,type,body,is_read,created_at,post_id,comment_id,'
            'actor:profiles!actor_id($_profileCols)')
        .order('created_at', ascending: false)
        .limit(60);
    final females = <String>{};
    try {
      final ids = {
        for (final r in rows)
          if (r['actor'] != null) (r['actor'] as Map)['id'] as String
      }.toList();
      final g = await _sb.rpc('visible_genders', params: {'ids': ids});
      for (final e in g as List) {
        if (e['gender'] == 'female') females.add(e['id'] as String);
      }
    } catch (_) {
      // قبل تشغيل update20.sql تبقى الصيغة المذكّرة
    }
    return [
      for (final r in rows)
        if (r['actor'] != null)
          () {
            final user = _user(r['actor'] as Map<String, dynamic>);
            final type = notificationTypeFrom(r['type']);
            final body = (r['body'] as String?) ?? '';
            return AppNotification(
              id: r['id'] as String,
              user: user,
              type: type,
              text: type == NotificationType.mention &&
                      r['comment_id'] != null
                  ? '${females.contains(user.id) ? 'ذكرتك' : 'ذكرك'} ${user.name} في تعليق'
                  : notificationSentence(type, user.name,
                      female: females.contains(user.id)),
              preview: (type == NotificationType.comment ||
                          type == NotificationType.reply ||
                          type == NotificationType.mention ||
                          type == NotificationType.storyReaction) &&
                      body.isNotEmpty
                  ? body
                  : null,
              postId: r['post_id'] as String?,
              commentId: r['comment_id'] as String?,
              createdAt: _time(r['created_at']),
              isRead: r['is_read'] == true,
            );
          }(),
    ];
  }
}

class SupabaseSocialRepository implements SocialRepository {
  @override
  Future<void> setReaction(String postId, String? reaction,
      {int level = 1}) async {
    final me = _myId;
    if (me == null) return;
    if (reaction != null) {
      try {
        await _sb.from('likes').upsert(
          {
            'post_id': postId,
            'user_id': me,
            'reaction': reaction,
            'level': level.clamp(1, 3),
          },
          onConflict: 'post_id,user_id',
        );
      } catch (_) {
        // عمود level غير موجود بعد (update17 لم يُنفَّذ): احفظ التفاعل بدونه.
        await _sb.from('likes').upsert(
          {'post_id': postId, 'user_id': me, 'reaction': reaction},
          onConflict: 'post_id,user_id',
        );
      }
    } else {
      await _sb.from('likes').delete().eq('post_id', postId).eq('user_id', me);
    }
  }

  @override
  Future<List<PostComment>> comments(String postId) async {
    final rows = await _sb
        .from('comments')
        .select('id,text,created_at,parent_id,edited_at,'
            'author:profiles!author_id($_profileCols)')
        .eq('post_id', postId)
        .order('created_at', ascending: true)
        .limit(300);
    final ids = [for (final r in rows) r['id'] as String];
    final likes = <String, int>{};
    final dislikes = <String, int>{};
    final mine = <String, int>{};
    final mineKind = <String, String>{};
    if (ids.isNotEmpty) {
      final me = _myId;
      List<Map<String, dynamic>> rx;
      try {
        rx = await _sb
            .from('comment_reactions')
            .select('comment_id,user_id,value,reaction')
            .inFilter('comment_id', ids);
      } catch (_) {
        // عمود reaction غير موجود بعد (update18 لم يُنفَّذ).
        rx = await _sb
            .from('comment_reactions')
            .select('comment_id,user_id,value')
            .inFilter('comment_id', ids);
      }
      for (final r in rx) {
        final cid = r['comment_id'] as String;
        final v = (r['value'] as num).toInt();
        if (v == 1) likes[cid] = (likes[cid] ?? 0) + 1;
        if (v == -1) dislikes[cid] = (dislikes[cid] ?? 0) + 1;
        if (r['user_id'] == me) {
          mine[cid] = v;
          if (v == 1) mineKind[cid] = (r['reaction'] as String?) ?? 'heart';
        }
      }
    }
    return [
      for (final r in rows)
        if (r['author'] != null)
          PostComment(
            id: r['id'] as String,
            author: _user(r['author'] as Map<String, dynamic>),
            text: r['text'] as String,
            createdAt: _time(r['created_at']),
            parentId: r['parent_id'] as String?,
            editedAt: r['edited_at'] == null ? null : _time(r['edited_at']),
            likes: likes[r['id']] ?? 0,
            dislikes: dislikes[r['id']] ?? 0,
            myReaction: mine[r['id']] ?? 0,
            myKind: mineKind[r['id']],
          ),
    ];
  }

  @override
  Future<void> addComment(String postId, String text,
      {String? parentId}) async {
    await _sb.from('comments').insert({
      'post_id': postId,
      'text': text,
      if (parentId != null) 'parent_id': parentId,
    });
  }

  @override
  Future<void> reportComment(String commentId, String reason) async {
    await _sb
        .from('comment_reports')
        .insert({'comment_id': commentId, 'reason': reason});
  }

  @override
  Future<void> editComment(String commentId, String text) async {
    await _sb.from('comments').update({'text': text}).eq('id', commentId);
  }

  @override
  Future<void> deleteComment(String commentId) async {
    await _sb.from('comments').delete().eq('id', commentId);
  }

  @override
  Future<Post?> publicPost(String id) async {
    final r = await _sb.rpc('public_post', params: {'p_id': id});
    if (r is! Map) return null;
    return _postFromFeed({...Map<String, dynamic>.from(r), 'liked_by_me': false});
  }

  @override
  Future<void> reactToComment(String commentId, int value,
      {String reaction = 'heart'}) async {
    final me = _myId;
    if (me == null) return;
    if (value == 0) {
      await _sb
          .from('comment_reactions')
          .delete()
          .eq('comment_id', commentId)
          .eq('user_id', me);
    } else {
      try {
        await _sb.from('comment_reactions').upsert(
          {
            'comment_id': commentId,
            'user_id': me,
            'value': value,
            'reaction': reaction,
          },
          onConflict: 'comment_id,user_id',
        );
      } catch (_) {
        // عمود reaction غير موجود بعد (update18 لم يُنفَّذ).
        await _sb.from('comment_reactions').upsert(
          {'comment_id': commentId, 'user_id': me, 'value': value},
          onConflict: 'comment_id,user_id',
        );
      }
    }
  }

  @override
  Future<List<ChatMessage>> thread(String otherId,
      {DateTime? before, int limit = 60}) async {
    final me = _myId;
    if (me == null) return const [];
    final pair = 'and(sender_id.eq.$me,receiver_id.eq.$otherId),'
        'and(sender_id.eq.$otherId,receiver_id.eq.$me)';
    // من الأحدث (update30 ثم update29) إلى الأساسي، إن لم تُنفَّذ ملفات SQL بعد.
    const cols = [
      'id,text,created_at,sender_id,read_at,reply_to,edited_at,'
          'media_url,media_type,media_secs,whisper,whisper_seen_at,'
          'expires_at,pinned_at',
      'id,text,created_at,sender_id,read_at,reply_to,edited_at,'
          'media_url,media_type,media_secs,whisper,whisper_seen_at',
      'id,text,created_at,sender_id,read_at,reply_to,edited_at,'
          'media_url,media_type,media_secs',
      'id,text,created_at,sender_id,read_at,reply_to,edited_at',
      'id,text,created_at,sender_id,read_at,reply_to',
      'id,text,created_at,sender_id,read_at',
    ];
    List<dynamic>? rows;
    Object? lastError;
    for (final c in cols) {
      try {
        var q = _sb.from('messages').select(c).or(pair);
        if (before != null) {
          q = q.lt('created_at', before.toUtc().toIso8601String());
        }
        // نجلب الأحدث أولاً ثم نعكس الترتيب، حتى تظهر آخر الرسائل دائماً
        // (سابقاً كانت تُجلب أقدم 200 رسالة فقط).
        final got = await q.order('created_at', ascending: false).limit(limit);
        rows = got.reversed.toList();
        break;
      } catch (e) {
        lastError = e;
      }
    }
    if (rows == null) throw lastError ?? Exception('thread failed');
    return [
      for (final r in rows)
        ChatMessage(
          id: r['id'] as String,
          mine: r['sender_id'] == me,
          text: bawhLabel(r['text'] as String),
          bawh: (r['text'] as String).startsWith('bawh:'),
          createdAt: _time(r['created_at']),
          readAt: r['read_at'] == null ? null : _time(r['read_at']),
          replyToId: r['reply_to'] as String?,
          editedAt: r['edited_at'] == null ? null : _time(r['edited_at']),
          mediaUrl: r['media_url'] as String?,
          mediaType: r['media_type'] as String?,
          mediaSecs: r['media_secs'] as int?,
          whisper: r['whisper'] == true,
          whisperSeenAt:
              r['whisper_seen_at'] == null ? null : _time(r['whisper_seen_at']),
          expiresAt: r['expires_at'] == null ? null : _time(r['expires_at']),
          pinnedAt: r['pinned_at'] == null ? null : _time(r['pinned_at']),
        ),
    ];
  }

  @override
  Future<void> sendMessage(String toId, String text,
      {String? replyTo,
      bool whisper = false,
      DateTime? expiresAt}) async {
    await _sb.from('messages').insert({
      'receiver_id': toId,
      'text': text,
      if (replyTo != null) 'reply_to': replyTo,
      if (whisper) 'whisper': true,
      if (expiresAt != null) 'expires_at': expiresAt.toUtc().toIso8601String(),
    });
  }

  @override
  Future<void> pinMessage(String id, bool pin) async {
    await _sb.rpc('pin_message', params: {'p_id': id, 'p_pin': pin});
  }

  @override
  Future<void> markWhisperSeen(String id) async {
    await _sb.rpc('mark_whisper_seen', params: {'p_id': id});
  }

  @override
  Future<Map<String, List<MessageReaction>>> messageReactions(
      List<String> ids) async {
    if (ids.isEmpty) return const {};
    final rows = await _sb
        .from('message_reactions')
        .select('message_id,user_id,reaction')
        .inFilter('message_id', ids);
    final out = <String, List<MessageReaction>>{};
    for (final r in rows) {
      (out[r['message_id'] as String] ??= []).add(
          MessageReaction(r['user_id'] as String, r['reaction'] as String));
    }
    return out;
  }

  @override
  Future<void> reactToMessage(String id, String reaction) async {
    await _sb.rpc('react_message', params: {'p_id': id, 'p_reaction': reaction});
  }

  @override
  Future<String?> chatTheme(String otherId) async {
    final me = _myId;
    if (me == null) return null;
    final ids = [me, otherId]..sort();
    final row = await _sb
        .from('chat_themes')
        .select('theme')
        .eq('user_a', ids[0])
        .eq('user_b', ids[1])
        .maybeSingle();
    return row?['theme'] as String?;
  }

  @override
  Future<void> setChatTheme(String otherId, String theme) async {
    await _sb.rpc('set_chat_theme',
        params: {'p_other': otherId, 'p_theme': theme});
  }

  @override
  Future<void> sendMedia(String toId, Uint8List bytes, String mimeType,
      {required String type,
      int? secs,
      String? replyTo,
      bool whisper = false,
      DateTime? expiresAt}) async {
    final me = _myId;
    if (me == null) throw Exception('not signed in');
    final ext = switch (mimeType) {
      'image/png' => 'png',
      'image/webp' => 'webp',
      'image/gif' => 'gif',
      'audio/mp4' || 'audio/m4a' || 'audio/x-m4a' => 'm4a',
      'audio/aac' => 'aac',
      'audio/ogg' => 'ogg',
      'audio/webm' => 'webm',
      'audio/wav' => 'wav',
      'audio/mpeg' => 'mp3',
      _ => type == 'audio' ? 'm4a' : 'jpg',
    };
    final path = '$me/${DateTime.now().microsecondsSinceEpoch}.$ext';
    final bucket = _sb.storage.from('chat-media');
    await bucket.uploadBinary(path, bytes,
        fileOptions: FileOptions(contentType: mimeType));
    await _sb.from('messages').insert({
      'receiver_id': toId,
      'text': '',
      'media_url': bucket.getPublicUrl(path),
      'media_type': type,
      if (secs != null) 'media_secs': secs,
      if (replyTo != null) 'reply_to': replyTo,
      if (whisper) 'whisper': true,
      if (expiresAt != null) 'expires_at': expiresAt.toUtc().toIso8601String(),
    });
  }

  @override
  Future<void> editMessage(String id, String text) async {
    await _sb.rpc('edit_message', params: {'p_id': id, 'p_text': text});
  }

  @override
  Future<void> deleteMessage(String id) async {
    await _sb.rpc('delete_message', params: {'p_id': id});
  }

  @override
  Future<void> markThreadRead(String otherId) async {
    final me = _myId;
    if (me == null) return;
    await _sb
        .from('messages')
        .update({'read_at': DateTime.now().toUtc().toIso8601String()})
        .eq('sender_id', otherId)
        .eq('receiver_id', me)
        .isFilter('read_at', null);
  }

  @override
  Future<void> markNotificationsRead() async {
    final me = _myId;
    if (me == null) return;
    await _sb
        .from('notifications')
        .update({'is_read': true})
        .eq('user_id', me)
        .eq('is_read', false);
  }

  @override
  Future<Set<String>> followingIds() async {
    final me = _myId;
    if (me == null) return const {};
    final rows =
        await _sb.from('follows').select('following_id').eq('follower_id', me);
    return {for (final r in rows) r['following_id'] as String};
  }

  @override
  Future<void> setFollow(String userId, bool follow) async {
    final me = _myId;
    if (me == null) return;
    if (follow) {
      try {
        await _sb.from('follows').insert({'following_id': userId});
      } on PostgrestException catch (e) {
        if (e.code != '23505') rethrow;
      }
    } else {
      await _sb
          .from('follows')
          .delete()
          .eq('follower_id', me)
          .eq('following_id', userId);
    }
  }

  @override
  Future<List<StoryGroup>> stories() async {
    final me = _myId;
    final since =
        DateTime.now().toUtc().subtract(storyLifetime).toIso8601String();
    Future<List<Map<String, dynamic>>> fetchRows(String cols) => _sb
        .from('stories')
        .select('$cols author:profiles!author_id($_profileCols)')
        .gte('created_at', since)
        .order('created_at', ascending: true);
    List<Map<String, dynamic>> rows;
    try {
      rows = await fetchRows('id,text,created_at,image_url,text_dx,text_dy,'
          'text_scale,bg_color,text_font,text_color,');
    } catch (_) {
      try {
        // احتياط: قبل تشغيل update15.sql
        rows = await fetchRows(
            'id,text,created_at,image_url,text_dx,text_dy,text_scale,bg_color,');
      } catch (_) {
        // احتياط: قبل تشغيل update14.sql
        rows = await fetchRows('id,text,created_at,image_url,');
      }
    }

    // قصص أخفيتُها
    final hidden = <String>{};
    if (me != null) {
      final h = await _sb
          .from('story_hidden')
          .select('hidden_user_id')
          .eq('user_id', me);
      for (final r in h) {
        hidden.add(r['hidden_user_id'] as String);
      }
    }

    final ids = [for (final r in rows) r['id'] as String];
    final viewed = <String>{};
    final counts = <String, int>{};
    final mine = <String, String>{};
    if (me != null && ids.isNotEmpty) {
      // الأمان (RLS): أرى مشاهداتي فقط + كل مشاهدات قصصي
      final v = await _sb
          .from('story_views')
          .select('story_id,viewer_id')
          .inFilter('story_id', ids);
      for (final r in v) {
        final sid = r['story_id'] as String;
        if (r['viewer_id'] == me) {
          viewed.add(sid);
        } else {
          counts[sid] = (counts[sid] ?? 0) + 1;
        }
      }
      final rx = await _sb
          .from('story_reactions')
          .select('story_id,emoji')
          .eq('user_id', me)
          .inFilter('story_id', ids);
      for (final r in rx) {
        mine[r['story_id'] as String] = r['emoji'] as String;
      }
    }

    final users = <String, AppUser>{};
    final items = <String, List<Story>>{};
    for (final r in rows) {
      final a = r['author'] as Map<String, dynamic>?;
      if (a == null) continue;
      final u = _user(a);
      if (u.id != me && hidden.contains(u.id)) continue;
      users[u.id] = u;
      final sid = r['id'] as String;
      (items[u.id] ??= []).add(
        Story(
          id: sid,
          text: (r['text'] as String?) ?? '',
          createdAt: _time(r['created_at']),
          imageUrl: r['image_url'] as String?,
          textDx: (r['text_dx'] as num?)?.toDouble(),
          textDy: (r['text_dy'] as num?)?.toDouble(),
          textScale: (r['text_scale'] as num?)?.toDouble() ?? 1.0,
          bgColor: (r['bg_color'] as num?)?.toInt(),
          textFont: r['text_font'] as String?,
          textColor: (r['text_color'] as num?)?.toInt(),
          viewCount: counts[sid] ?? 0,
          viewed: u.id == me || viewed.contains(sid),
          myReaction: mine[sid],
        ),
      );
    }
    final groups = [
      for (final e in users.entries)
        StoryGroup(user: e.value, items: items[e.key]!),
    ];
    // غير المشاهَدة أولاً
    groups.sort((a, b) {
      if (a.allViewed == b.allViewed) return 0;
      return a.allViewed ? 1 : -1;
    });
    return groups;
  }

  @override
  Future<void> addStory(
    String text, {
    String? imageUrl,
    double? textDx,
    double? textDy,
    double? textScale,
    int? bgColor,
    String? textFont,
    int? textColor,
  }) async {
    await _sb.from('stories').insert({
      'text': text,
      if (imageUrl != null) 'image_url': imageUrl,
      if (textDx != null) 'text_dx': textDx,
      if (textDy != null) 'text_dy': textDy,
      if (textScale != null) 'text_scale': textScale,
      if (bgColor != null) 'bg_color': bgColor,
      if (textFont != null) 'text_font': textFont,
      if (textColor != null) 'text_color': textColor,
    });
  }

  @override
  Future<void> deleteStory(String id) async {
    await _sb.from('stories').delete().eq('id', id);
  }

  @override
  Future<void> markStoryViewed(String id) async {
    final me = _myId;
    if (me == null) return;
    try {
      await _sb.from('story_views').upsert(
        {'story_id': id, 'viewer_id': me},
        onConflict: 'story_id,viewer_id',
        ignoreDuplicates: true,
      );
    } catch (_) {}
  }

  @override
  Future<void> reactToStory(String id, String? emoji) async {
    final me = _myId;
    if (me == null) return;
    if (emoji == null) {
      await _sb
          .from('story_reactions')
          .delete()
          .eq('story_id', id)
          .eq('user_id', me);
    } else {
      await _sb.from('story_reactions').upsert(
        {'story_id': id, 'user_id': me, 'emoji': emoji},
        onConflict: 'story_id,user_id',
      );
    }
  }

  @override
  Future<List<StoryViewerInfo>> storyViewers(String id) async {
    final views = await _sb
        .from('story_views')
        .select('viewed_at,viewer:profiles!viewer_id($_profileCols)')
        .eq('story_id', id)
        .order('viewed_at', ascending: false);
    final rx =
        await _sb.from('story_reactions').select('user_id,emoji').eq('story_id', id);
    final emojis = {
      for (final r in rx) r['user_id'] as String: r['emoji'] as String,
    };
    return [
      for (final r in views)
        if (r['viewer'] != null)
          StoryViewerInfo(
            user: _user(r['viewer'] as Map<String, dynamic>),
            viewedAt: _time(r['viewed_at']),
            reaction: emojis[(r['viewer'] as Map<String, dynamic>)['id']],
          ),
    ];
  }

  @override
  Future<StoryPrivacy> storyPrivacy() async {
    final me = _myId;
    if (me == null) return const StoryPrivacy();
    final m = await _sb
        .from('story_privacy')
        .select('mode')
        .eq('user_id', me)
        .maybeSingle();
    final allowed = await _sb
        .from('story_allowed')
        .select('u:profiles!user_id($_profileCols)')
        .eq('owner_id', me);
    final excluded = await _sb
        .from('story_excluded')
        .select('u:profiles!user_id($_profileCols)')
        .eq('owner_id', me);
    return StoryPrivacy(
      mode: (m?['mode'] as String?) ?? 'followers',
      allowed: [
        for (final r in allowed)
          if (r['u'] != null) _user(r['u'] as Map<String, dynamic>),
      ],
      excluded: [
        for (final r in excluded)
          if (r['u'] != null) _user(r['u'] as Map<String, dynamic>),
      ],
    );
  }

  @override
  Future<void> setStoryMode(String mode) async {
    final me = _myId;
    if (me == null) return;
    await _sb.from('story_privacy').upsert(
      {
        'user_id': me,
        'mode': mode,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      onConflict: 'user_id',
    );
  }

  Future<void> _replaceList(String table, List<String> ids) async {
    final me = _myId;
    if (me == null) return;
    await _sb.from(table).delete().eq('owner_id', me);
    if (ids.isEmpty) return;
    await _sb.from(table).insert([
      for (final id in ids.toSet())
        if (id != me) {'owner_id': me, 'user_id': id},
    ]);
  }

  @override
  Future<void> setStoryAllowed(List<String> ids) =>
      _replaceList('story_allowed', ids);

  @override
  Future<void> setStoryExcluded(List<String> ids) =>
      _replaceList('story_excluded', ids);

  @override
  Future<void> setStoriesHidden(String userId, bool hidden) async {
    final me = _myId;
    if (me == null) return;
    if (hidden) {
      await _sb.from('story_hidden').upsert(
        {'user_id': me, 'hidden_user_id': userId},
        onConflict: 'user_id,hidden_user_id',
        ignoreDuplicates: true,
      );
    } else {
      await _sb
          .from('story_hidden')
          .delete()
          .eq('user_id', me)
          .eq('hidden_user_id', userId);
    }
  }

  @override
  Future<List<AppUser>> hiddenStoryUsers() async {
    final me = _myId;
    if (me == null) return const [];
    final rows = await _sb
        .from('story_hidden')
        .select('u:profiles!hidden_user_id($_profileCols)')
        .eq('user_id', me);
    return [
      for (final r in rows)
        if (r['u'] != null) _user(r['u'] as Map<String, dynamic>),
    ];
  }

  @override
  Future<Post?> postById(String id) async {
    final row =
        await _sb.from('posts_feed').select().eq('id', id).maybeSingle();
    return row == null ? null : _postFromFeed(row);
  }

  @override
  Future<String?> uploadPostImage(Uint8List bytes, String mimeType) async {
    final me = _myId;
    if (me == null) return null;
    final ext = switch (mimeType) {
      'image/png' => 'png',
      'image/webp' => 'webp',
      'image/gif' => 'gif',
      _ => 'jpg',
    };
    final path = '$me/${DateTime.now().microsecondsSinceEpoch}.$ext';
    final bucket = _sb.storage.from('post-images');
    await bucket.uploadBinary(
      path,
      bytes,
      fileOptions: FileOptions(contentType: mimeType),
    );
    return bucket.getPublicUrl(path);
  }

  @override
  Future<List<AppUser>> searchUsers(String query) async {
    // البحث باليوزر (handle) فقط
    final q = query
        .replaceAll('@', '')
        .replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
    final rows = await _sb
        .from('profiles')
        .select(_profileCols)
        .neq('id', _myId ?? '')
        .ilike('handle', '$q%')
        .limit(15);
    return _dropInactive(rows.map(_user).toList());
  }
}


class SupabaseProfileRepository implements ProfileRepository {
  static const _cols = 'id,name,handle,color_value,bio,location,created_at,'
      'is_private,avatar_visibility,cover_visibility,'
      'profile_avatars(url),profile_covers(url)';

  @override
  Future<ProfileData> myProfile() async {
    final me = _myId;
    if (me == null) throw StateError('غير مسجّل');
    final row = await _sb.from('profiles').select(_cols).eq('id', me).single();

    DateTime? birth;
    try {
      final p = await _sb
          .from('profile_private')
          .select('birth_date')
          .eq('id', me)
          .maybeSingle();
      final b = p?['birth_date'];
      if (b is String) birth = DateTime.tryParse(b);
    } catch (_) {}

    final followers =
        await _sb.from('follows').select('follower_id').eq('following_id', me);
    final following =
        await _sb.from('follows').select('following_id').eq('follower_id', me);
    final posts = await _sb.from('posts').select('id').eq('author_id', me);
    final friends = await _sb
        .from('friendships')
        .select('requester_id')
        .eq('status', 'accepted');

    return ProfileData(
      user: _user(row),
      coverUrl: _embedUrl(row['profile_covers']),
      location: (row['location'] as String?) ?? '',
      birthDate: birth,
      joinedAt: row['created_at'] == null ? null : _time(row['created_at']),
      followers: followers.length,
      following: following.length,
      postsCount: posts.length,
      friendsCount: friends.length,
      isPrivate: row['is_private'] == true,
      avatarVisibility: (row['avatar_visibility'] as String?) ?? 'public',
      coverVisibility: (row['cover_visibility'] as String?) ?? 'public',
      friendState: 'self',
    );
  }

  @override
  Future<ProfileData?> profileOf(String userId) async {
    final r = await _sb.rpc('profile_card', params: {'p_user': userId});
    if (r is! Map) return null;
    final m = Map<String, dynamic>.from(r);
    return ProfileData(
      user: AppUser(
        id: m['id'] as String,
        name: (m['name'] as String?) ?? 'مستخدم',
        handle: (m['handle'] as String?) ?? '',
        colorValue: _int(m['color_value'], _defaultColor),
        bio: (m['bio'] as String?) ?? '',
        avatarUrl: _nz(m['avatar_url']),
      ),
      coverUrl: _nz(m['cover_url']),
      location: (m['location'] as String?) ?? '',
      joinedAt: m['created_at'] == null ? null : _time(m['created_at']),
      followers: _int(m['followers']),
      following: _int(m['following']),
      postsCount: _int(m['posts']),
      friendsCount: _int(m['friends']),
      isPrivate: m['is_private'] == true,
      locked: m['locked'] == true,
      friendState: (m['friend_state'] as String?) ?? 'none',
      isFollowing: m['is_following'] == true,
    );
  }

  @override
  Future<String?> userIdByHandle(String handle) async {
    final h = handle.replaceAll('@', '').trim().toLowerCase();
    if (h.isEmpty) return null;
    final row = await _sb
        .from('profiles')
        .select('id')
        .eq('handle', h)
        .maybeSingle();
    return row?['id'] as String?;
  }

  @override
  Future<List<Post>> myPosts() async {
    final me = _myId;
    if (me == null) return const [];
    return postsOf(me);
  }

  @override
  Future<List<Community>> communitiesOf(String userId) async {
    try {
      final rows = await _sb
          .from('community_members')
          .select('communities(id,name,description,community_members(count))')
          .eq('user_id', userId);
      return [
        for (final r in rows)
          if (r['communities'] case final Map c)
            Community(
              id: c['id'] as String,
              name: (c['name'] as String?) ?? '',
              description: (c['description'] as String?) ?? '',
              members: SupabaseSearchRepository._countOf(c['community_members']),
            ),
      ];
    } on PostgrestException {
      // جدول المجتمعات غير منشأ بعد (نفّذ supabase/update8.sql)
      return const [];
    }
  }

  @override
  Future<List<Post>> postsOf(String userId) async {
    final rows = await _sb
        .from('posts_feed')
        .select()
        .eq('author_id', userId)
        .order('created_at', ascending: false)
        .limit(50);
    return rows.map(_postFromFeed).toList();
  }

  @override
  Future<bool> followsMe(String userId) async {
    final me = _myId;
    if (me == null) return false;
    final r = await _sb
        .from('follows')
        .select('follower_id')
        .eq('follower_id', userId)
        .eq('following_id', me)
        .maybeSingle();
    return r != null;
  }

  @override
  Future<void> reportUser(String userId, String reason) async {
    await _sb
        .from('user_reports')
        .insert({'reported_id': userId, 'reason': reason});
  }

  @override
  Future<void> blockUser(String userId) async {
    await _sb.rpc('block_user', params: {'p_target': userId});
  }

  @override
  Future<void> unblockUser(String userId) async {
    await _sb.rpc('unblock_user', params: {'p_target': userId});
  }

  @override
  Future<bool> isBlocked(String userId) async {
    final me = _myId;
    if (me == null) return false;
    final r = await _sb
        .from('blocks')
        .select('blocked_id')
        .eq('blocker_id', me)
        .eq('blocked_id', userId)
        .maybeSingle();
    return r != null;
  }

  @override
  Future<List<AppUser>> blockedUsers() async {
    final me = _myId;
    if (me == null) return const [];
    final rows = await _sb
        .from('blocks')
        .select('u:profiles!blocked_id($_profileCols)')
        .eq('blocker_id', me)
        .order('created_at', ascending: false);
    return [
      for (final r in rows)
        if (r['u'] != null) _user(r['u'] as Map<String, dynamic>),
    ];
  }

  @override
  Future<Map<String, int>> sharedActivity(String userId) async {
    final r = await _sb.rpc('shared_activity', params: {'p_other': userId});
    if (r is! Map) return const {};
    return {for (final e in r.entries) '${e.key}': _int(e.value)};
  }

  @override
  Future<String> friendRequest(String userId) async =>
      (await _sb.rpc('friend_request', params: {'p_target': userId})) as String;

  @override
  Future<String> friendRespond(String userId, bool accept) async => (await _sb
      .rpc('friend_respond',
          params: {'p_requester': userId, 'p_accept': accept})) as String;

  @override
  Future<String> friendRemove(String userId) async =>
      (await _sb.rpc('friend_remove', params: {'p_other': userId})) as String;

  @override
  Future<List<AppUser>> incomingRequests() async {
    final me = _myId;
    if (me == null) return const [];
    final rows = await _sb
        .from('friendships')
        .select('created_at,requester:profiles!requester_id($_profileCols)')
        .eq('addressee_id', me)
        .eq('status', 'pending')
        .order('created_at', ascending: false);
    return [
      for (final r in rows)
        if (r['requester'] != null)
          _user(r['requester'] as Map<String, dynamic>),
    ];
  }

  @override
  Future<List<AppUser>> followers() async {
    final me = _myId;
    if (me == null) return const [];
    final rows = await _sb
        .from('follows')
        .select('created_at,follower:profiles!follower_id($_profileCols)')
        .eq('following_id', me)
        .order('created_at', ascending: false);
    return [
      for (final r in rows)
        if (r['follower'] != null) _user(r['follower'] as Map<String, dynamic>),
    ];
  }

  @override
  Future<List<AppUser>> connectionsOf(String userId, String kind) async {
    final r = await _sb.rpc('profile_connections',
        params: {'p_user': userId, 'p_kind': kind});
    if (r is! List) return const [];
    final list = [
      for (final e in r)
        if (e is Map)
          AppUser(
            id: e['id'] as String,
            name: (e['name'] as String?) ?? 'مستخدم',
            handle: (e['handle'] as String?) ?? '',
            colorValue: _int(e['color_value'], _defaultColor),
            bio: (e['bio'] as String?) ?? '',
            avatarUrl: _nz(e['avatar_url']),
          ),
    ];
    final off = await _inactiveIds(list.map((u) => u.id));
    return off.isEmpty
        ? list
        : [for (final u in list) off.contains(u.id) ? _asInactive(u) : u];
  }

  @override
  Future<void> removeFollower(String userId) async {
    await _sb.rpc('remove_follower', params: {'p_follower': userId});
  }

  @override
  Future<List<PostLiker>> likers(String postId) async {
    List<Map<String, dynamic>> rows;
    try {
      rows = await _sb
          .from('likes')
          .select(
              'created_at,reaction,level,user:profiles!user_id($_profileCols)')
          .eq('post_id', postId)
          .order('created_at', ascending: false)
          .limit(200);
    } catch (_) {
      // عمود level غير موجود بعد (update17 لم يُنفَّذ).
      rows = await _sb
          .from('likes')
          .select('created_at,reaction,user:profiles!user_id($_profileCols)')
          .eq('post_id', postId)
          .order('created_at', ascending: false)
          .limit(200);
    }
    return [
      for (final r in rows)
        if (r['user'] != null)
          PostLiker(
            _user(r['user'] as Map<String, dynamic>),
            (r['reaction'] as String?) ?? 'heart',
            level: _int(r['level'], 1).clamp(1, 3).toInt(),
          ),
    ];
  }

  @override
  Future<void> updatePrivacy({
    bool? isPrivate,
    String? avatarVisibility,
    String? coverVisibility,
  }) async {
    final me = _myId;
    if (me == null) throw StateError('غير مسجّل');
    final data = <String, dynamic>{
      if (isPrivate != null) 'is_private': isPrivate,
      if (avatarVisibility != null) 'avatar_visibility': avatarVisibility,
      if (coverVisibility != null) 'cover_visibility': coverVisibility,
    };
    if (data.isEmpty) return;
    await _sb.from('profiles').update(data).eq('id', me);
  }

  @override
  Future<void> update(ProfileEdit e) async {
    final me = _myId;
    if (me == null) throw StateError('غير مسجّل');

    final oldAvatar = _nz((await _sb
        .from('profile_avatars')
        .select('url')
        .eq('user_id', me)
        .maybeSingle())?['url']);
    final oldCover = _nz((await _sb
        .from('profile_covers')
        .select('url')
        .eq('user_id', me)
        .maybeSingle())?['url']);

    final data = <String, dynamic>{};
    final meta = <String, dynamic>{};
    String? staleAvatar;
    String? staleCover;

    if (e.name != null) {
      data['name'] = e.name;
      meta['name'] = e.name;
    }
    if (e.bio != null) data['bio'] = e.bio;
    if (e.location != null) data['location'] = e.location;

    if (e.avatarBytes != null) {
      final url = await _upload(
          me, 'avatar', e.avatarBytes!, e.avatarMime ?? 'image/jpeg');
      await _sb.from('profile_avatars').upsert({'user_id': me, 'url': url});
      meta['avatar'] = url;
      staleAvatar = oldAvatar;
    } else if (e.removeAvatar) {
      await _sb.from('profile_avatars').delete().eq('user_id', me);
      meta['avatar'] = '';
      staleAvatar = oldAvatar;
    }

    if (e.coverBytes != null) {
      final url = await _upload(
          me, 'cover', e.coverBytes!, e.coverMime ?? 'image/jpeg');
      await _sb.from('profile_covers').upsert({'user_id': me, 'url': url});
      staleCover = oldCover;
    } else if (e.removeCover) {
      await _sb.from('profile_covers').delete().eq('user_id', me);
      staleCover = oldCover;
    }

    if (data.isNotEmpty) {
      await _sb.from('profiles').update(data).eq('id', me);
    }
    if (meta.isNotEmpty) {
      await _sb.auth.updateUser(UserAttributes(data: meta));
    }
    await _removeOld(staleAvatar);
    await _removeOld(staleCover);
  }

  Future<String> _upload(
      String me, String kind, Uint8List bytes, String mimeType) async {
    final ext = switch (mimeType) {
      'image/png' => 'png',
      'image/webp' => 'webp',
      'image/gif' => 'gif',
      _ => 'jpg',
    };
    final path = '$me/${kind}_${DateTime.now().microsecondsSinceEpoch}.$ext';
    final bucket = _sb.storage.from('profile-images');
    await bucket.uploadBinary(
      path,
      bytes,
      fileOptions: FileOptions(contentType: mimeType),
    );
    return bucket.getPublicUrl(path);
  }

  Future<void> _removeOld(String? url) async {
    if (url == null) return;
    const marker = '/profile-images/';
    final i = url.indexOf(marker);
    if (i < 0) return;
    final path =
        Uri.decodeComponent(url.substring(i + marker.length).split('?').first);
    try {
      await _sb.storage.from('profile-images').remove([path]);
    } catch (_) {}
  }
}

/// البحث الشامل (أشخاص، مجتمعات، منشورات، كلمات مفتاحية).
class SupabaseSearchRepository implements SearchRepository {
  /// يزيل المحارف التي تكسر صيغة فلاتر PostgREST أو تعمل كرموز بدل.
  static String _clean(String q) => q
      .replaceAll(RegExp(r'[,()*%\\]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  @override
  Future<List<AppUser>> people(String query) async {
    final q = _clean(query.replaceAll('@', ''));
    if (q.isEmpty) return const [];
    final rows = await _sb
        .from('profiles')
        .select(_profileCols)
        .neq('id', _myId ?? '')
        .or('handle.ilike.%$q%,name.ilike.%$q%')
        .limit(30);
    final low = q.toLowerCase();
    int rank(AppUser u) =>
        u.handle.toLowerCase().startsWith(low) ||
                u.name.toLowerCase().startsWith(low)
            ? 0
            : 1;
    final users = await _dropInactive(rows.map(_user).toList());
    users.sort((a, b) => rank(a).compareTo(rank(b)));
    return users;
  }

  @override
  Future<List<Community>> communities(String query) async {
    final q = _clean(query);
    if (q.isEmpty) return const [];
    try {
      final rows = await _sb
          .from('communities')
          .select('id,name,description,community_members(count)')
          .or('name.ilike.%$q%,description.ilike.%$q%')
          .limit(30);
      return [
        for (final r in rows)
          Community(
            id: r['id'] as String,
            name: (r['name'] as String?) ?? '',
            description: (r['description'] as String?) ?? '',
            members: _countOf(r['community_members']),
          ),
      ];
    } on PostgrestException {
      // جدول المجتمعات غير منشأ بعد (نفّذ supabase/update8.sql)
      return const [];
    }
  }

  @override
  Future<List<GroupHit>> groups(String query) async {
    final q = _clean(query);
    if (q.isEmpty) return const [];
    try {
      final rows = await _sb
          .from('community_groups')
          .select('id,community_id,name,description,privacy,'
              'communities(id,name,description,community_members(count))')
          .or('name.ilike.%$q%,description.ilike.%$q%')
          .limit(30);
      return [
        for (final r in rows)
          if (r['communities'] case final Map c)
            GroupHit(
              group: CommunityGroup(
                id: r['id'] as String,
                communityId: r['community_id'] as String,
                name: (r['name'] as String?) ?? '',
                description: (r['description'] as String?) ?? '',
                privacy: GroupPrivacy.fromDb(r['privacy']),
              ),
              community: Community(
                id: c['id'] as String,
                name: (c['name'] as String?) ?? '',
                description: (c['description'] as String?) ?? '',
                members: _countOf(c['community_members']),
              ),
            ),
      ];
    } on PostgrestException {
      // جدول المجموعات غير منشأ بعد (نفّذ supabase/update25.sql)
      return const [];
    }
  }

  @override
  Future<List<Community>> allCommunities() async {
    try {
      final rows = await _sb
          .from('communities')
          .select('id,name,description,community_members(count)')
          .limit(50);
      final list = [
        for (final r in rows)
          Community(
            id: r['id'] as String,
            name: (r['name'] as String?) ?? '',
            description: (r['description'] as String?) ?? '',
            members: _countOf(r['community_members']),
          ),
      ];
      list.sort((a, b) => b.members.compareTo(a.members));
      return list;
    } on PostgrestException {
      // جدول المجتمعات غير منشأ بعد (نفّذ supabase/update8.sql)
      return const [];
    }
  }

  static int _countOf(Object? v) =>
      v is List && v.isNotEmpty && v.first is Map
          ? _int((v.first as Map)['count'])
          : 0;

  @override
  Future<List<Post>> posts(String query) async {
    final q = _clean(query);
    if (q.isEmpty) return const [];
    final rows = await _sb
        .from('posts_feed')
        .select()
        .ilike('text', '%$q%')
        .order('created_at', ascending: false)
        .limit(30);
    return rows.map(_postFromFeed).toList();
  }

  @override
  Future<List<KeywordHit>> keywords(String query) async {
    final q = _clean(query.replaceAll('#', ''));
    if (q.isEmpty) return const [];
    final rows = await _sb
        .from('posts_feed')
        .select('text')
        .ilike('text', '%$q%')
        .order('created_at', ascending: false)
        .limit(150);
    return extractKeywords([for (final r in rows) r['text'] as String], q);
  }
}

/// المجتمعات ومجموعاتها (الجداول والدوال في supabase/update9.sql).
class SupabaseCommunityRepository implements CommunityRepository {
  @override
  Future<bool> isMember(String communityId) async {
    final me = _myId;
    if (me == null) return false;
    final r = await _sb
        .from('community_members')
        .select('user_id')
        .eq('community_id', communityId)
        .eq('user_id', me)
        .maybeSingle();
    return r != null;
  }

  @override
  Future<void> setMembership(String communityId, bool join) async {
    await _sb.rpc(join ? 'join_community' : 'leave_community',
        params: {'p_community': communityId});
  }

  @override
  Future<List<CommunityGroup>> groups(String communityId) async {
    final rows = await _sb
        .rpc('list_community_groups', params: {'p_community': communityId});
    return [
      for (final r in (rows as List).cast<Map<String, dynamic>>())
        CommunityGroup(
          id: r['id'] as String,
          communityId: r['community_id'] as String,
          name: (r['name'] as String?) ?? '',
          description: (r['description'] as String?) ?? '',
          privacy: GroupPrivacy.fromDb(r['privacy']),
          members: _int(r['members']),
          status: GroupStatus.fromDb(r['my_status']),
          isOwner: r['is_owner'] == true,
          pendingRequests: _int(r['pending_requests']),
        ),
    ];
  }

  @override
  Future<void> createGroup(String communityId,
      {required String name,
      String description = '',
      GroupPrivacy privacy = GroupPrivacy.public}) async {
    await _sb.from('community_groups').insert({
      'community_id': communityId,
      'name': name.trim(),
      'description': description.trim(),
      'privacy': privacy.db,
    });
  }

  @override
  Future<void> updateGroup(String id,
      {String? name, String? description, GroupPrivacy? privacy}) async {
    final data = <String, dynamic>{
      if (name != null) 'name': name.trim(),
      if (description != null) 'description': description.trim(),
      if (privacy != null) 'privacy': privacy.db,
    };
    if (data.isEmpty) return;
    await _sb.from('community_groups').update(data).eq('id', id);
  }

  @override
  Future<void> deleteGroup(String id) async {
    await _sb.from('community_groups').delete().eq('id', id);
  }

  @override
  Future<GroupStatus> joinGroup(String id) async => GroupStatus.fromDb(
      await _sb.rpc('join_group', params: {'p_group': id}));

  @override
  Future<void> leaveGroup(String id) async {
    await _sb.rpc('leave_group', params: {'p_group': id});
  }

  @override
  Future<List<AppUser>> groupRequests(String id) async {
    final rows = await _sb
        .from('group_members')
        .select('profiles($_profileCols)')
        .eq('group_id', id)
        .eq('status', 'pending')
        .order('created_at');
    return [
      for (final r in rows)
        if (r['profiles'] case final Map<String, dynamic> p) _user(p),
    ];
  }

  @override
  Future<void> respondRequest(
      String groupId, String userId, bool accept) async {
    await _sb.rpc('respond_group_request',
        params: {'p_group': groupId, 'p_user': userId, 'p_accept': accept});
  }

  @override
  Future<List<GroupPost>> groupPosts(String groupId) async {
    final rows =
        await _sb.rpc('list_group_posts', params: {'p_group': groupId});
    return [
      for (final r in (rows as List).cast<Map<String, dynamic>>())
        GroupPost(
          id: r['id'] as String,
          author: _user(r['author'] as Map<String, dynamic>),
          kind: GroupPostKind.values.byName(r['kind'] as String),
          createdAt: _time(r['created_at']),
          title: (r['title'] as String?) ?? '',
          body: (r['body'] as String?) ?? '',
          options: [...((r['options'] as List?) ?? const []).cast<String>()],
          votes: [for (final v in (r['votes'] as List?) ?? const []) _int(v)],
          myVote: (r['my_vote'] as num?)?.toInt(),
          replies: _int(r['replies']),
        ),
    ];
  }

  @override
  Future<void> createGroupPost(String groupId,
      {required GroupPostKind kind,
      String title = '',
      String body = '',
      List<String> options = const []}) async {
    await _sb.from('group_posts').insert({
      'group_id': groupId,
      'kind': kind.name,
      'title': title,
      'body': body,
      'options': options,
    });
  }

  @override
  Future<void> deleteGroupPost(String postId) async {
    await _sb.from('group_posts').delete().eq('id', postId);
  }

  @override
  Future<void> votePoll(String postId, int option) async {
    await _sb.rpc('vote_group_poll',
        params: {'p_post': postId, 'p_option': option});
  }

  @override
  Future<List<GroupReply>> groupReplies(String postId) async {
    final rows = await _sb
        .from('group_post_replies')
        .select('body,created_at,profiles($_profileCols)')
        .eq('post_id', postId)
        .order('created_at');
    return [
      for (final r in rows)
        if (r['profiles'] case final Map<String, dynamic> p)
          GroupReply(
              _user(p), r['body'] as String, _time(r['created_at'])),
    ];
  }

  @override
  Future<void> addGroupReply(String postId, String body) async {
    await _sb
        .from('group_post_replies')
        .insert({'post_id': postId, 'body': body});
  }
}
