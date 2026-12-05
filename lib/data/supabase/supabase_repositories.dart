import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/utils/time_ago.dart';
import '../models/app_notification.dart';
import '../models/app_user.dart';
import '../models/chat_message.dart';
import '../models/conversation.dart';
import '../models/post.dart';
import '../models/post_comment.dart';
import '../models/profile_data.dart';
import '../models/story.dart';
import '../models/trending_topic.dart';
import '../repositories/repositories.dart';

SupabaseClient get _sb => Supabase.instance.client;

const _defaultColor = 0xFF6A3DF0;
const _profileCols = 'id,name,handle,color_value,bio,avatar_url';

String? _nz(Object? v) => v is String && v.isNotEmpty ? v : null;

int _int(Object? v, [int d = 0]) => v is num ? v.toInt() : d;

DateTime _time(Object? v) => DateTime.parse(v as String).toLocal();

AppUser _user(Map<String, dynamic> m) => AppUser(
      id: m['id'] as String,
      name: (m['name'] as String?) ?? 'مستخدم',
      handle: (m['handle'] as String?) ?? '',
      colorValue: _int(m['color_value'], _defaultColor),
      bio: (m['bio'] as String?) ?? '',
      avatarUrl: _nz(m['avatar_url']),
    );

String? get _myId => _sb.auth.currentUser?.id;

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
    return rows.map(_user).toList();
  }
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
      isLiked: r['liked_by_me'] == true,
      imageUrl: r['image_url'] as String?,
    );

class SupabasePostRepository implements PostRepository {
  SupabasePostRepository({required this.me});

  final AppUser me;

  @override
  Future<List<Post>> fetchFeed() async {
    final rows = await _sb
        .from('posts_feed')
        .select()
        .order('created_at', ascending: false)
        .limit(50);
    return rows.map(_postFromFeed).toList();
  }

  @override
  Future<Post> create(String text,
      {String visibility = 'public', String? imageUrl}) async {
    final row = await _sb
        .from('posts')
        .insert({
          'text': text,
          'visibility': visibility,
          if (imageUrl != null) 'image_url': imageUrl,
        })
        .select('id,created_at')
        .single();
    return Post(
      id: row['id'] as String,
      author: me,
      text: text,
      createdAt: _time(row['created_at']),
      imageUrl: imageUrl,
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
    final rows = await _sb
        .from('messages')
        .select('id,text,created_at,sender_id,receiver_id,read_at,'
            'sender:profiles!sender_id($_profileCols),'
            'receiver:profiles!receiver_id($_profileCols)')
        .or('sender_id.eq.$me,receiver_id.eq.$me')
        .order('created_at', ascending: false)
        .limit(300);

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
          lastMessage: '${mine ? 'أنت: ' : ''}${r['text']}',
          time: timeAgoAr(_time(r['created_at'])),
        ),
      );
    }
    return [
      for (final c in last.values)
        Conversation(
          id: c.id,
          user: c.user,
          lastMessage: c.lastMessage,
          time: c.time,
          unread: unread[c.id] ?? 0,
        ),
    ];
  }
}

class SupabaseNotificationRepository implements NotificationRepository {
  @override
  Future<List<AppNotification>> fetchNotifications() async {
    final rows = await _sb
        .from('notifications')
        .select('id,type,body,is_read,created_at,post_id,comment_id,'
            'actor:profiles!actor_id($_profileCols)')
        .order('created_at', ascending: false)
        .limit(60);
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
                  ? 'ذكرك ${user.name} في تعليق'
                  : notificationSentence(type, user.name),
              preview: (type == NotificationType.comment ||
                          type == NotificationType.mention) &&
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
  Future<void> setLike(String postId, bool liked) async {
    final me = _myId;
    if (me == null) return;
    if (liked) {
      try {
        await _sb.from('likes').insert({'post_id': postId});
      } on PostgrestException catch (e) {
        if (e.code != '23505') rethrow; // الإعجاب موجود مسبقاً
      }
    } else {
      await _sb.from('likes').delete().eq('post_id', postId).eq('user_id', me);
    }
  }

  @override
  Future<List<PostComment>> comments(String postId) async {
    final rows = await _sb
        .from('comments')
        .select('id,text,created_at,author:profiles!author_id($_profileCols)')
        .eq('post_id', postId)
        .order('created_at', ascending: true)
        .limit(100);
    return [
      for (final r in rows)
        if (r['author'] != null)
          PostComment(
            id: r['id'] as String,
            author: _user(r['author'] as Map<String, dynamic>),
            text: r['text'] as String,
            createdAt: _time(r['created_at']),
          ),
    ];
  }

  @override
  Future<void> addComment(String postId, String text) async {
    await _sb.from('comments').insert({'post_id': postId, 'text': text});
  }

  @override
  Future<List<ChatMessage>> thread(String otherId) async {
    final me = _myId;
    if (me == null) return const [];
    final rows = await _sb
        .from('messages')
        .select('id,text,created_at,sender_id')
        .or('and(sender_id.eq.$me,receiver_id.eq.$otherId),'
            'and(sender_id.eq.$otherId,receiver_id.eq.$me)')
        .order('created_at', ascending: true)
        .limit(200);
    return [
      for (final r in rows)
        ChatMessage(
          id: r['id'] as String,
          mine: r['sender_id'] == me,
          text: r['text'] as String,
          createdAt: _time(r['created_at']),
        ),
    ];
  }

  @override
  Future<void> sendMessage(String toId, String text) async {
    await _sb.from('messages').insert({'receiver_id': toId, 'text': text});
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
    final since =
        DateTime.now().toUtc().subtract(const Duration(hours: 24)).toIso8601String();
    final rows = await _sb
        .from('stories')
        .select('id,text,created_at,author:profiles!author_id($_profileCols)')
        .gte('created_at', since)
        .order('created_at', ascending: true);
    final users = <String, AppUser>{};
    final items = <String, List<Story>>{};
    for (final r in rows) {
      final a = r['author'] as Map<String, dynamic>?;
      if (a == null) continue;
      final u = _user(a);
      users[u.id] = u;
      (items[u.id] ??= []).add(
        Story(
          id: r['id'] as String,
          text: r['text'] as String,
          createdAt: _time(r['created_at']),
        ),
      );
    }
    return [for (final e in users.entries) StoryGroup(user: e.value, items: items[e.key]!)];
  }

  @override
  Future<void> addStory(String text) async {
    await _sb.from('stories').insert({'text': text});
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
    return rows.map(_user).toList();
  }
}


class SupabaseProfileRepository implements ProfileRepository {
  static const _cols =
      'id,name,handle,color_value,bio,avatar_url,cover_url,location,created_at';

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

    return ProfileData(
      user: _user(row),
      coverUrl: _nz(row['cover_url']),
      location: (row['location'] as String?) ?? '',
      birthDate: birth,
      joinedAt: row['created_at'] == null ? null : _time(row['created_at']),
      followers: followers.length,
      following: following.length,
      postsCount: posts.length,
    );
  }

  @override
  Future<List<Post>> myPosts() async {
    final me = _myId;
    if (me == null) return const [];
    final rows = await _sb
        .from('posts_feed')
        .select()
        .eq('author_id', me)
        .order('created_at', ascending: false)
        .limit(50);
    return rows.map(_postFromFeed).toList();
  }

  @override
  Future<void> update(ProfileEdit e) async {
    final me = _myId;
    if (me == null) throw StateError('غير مسجّل');

    final old = await _sb
        .from('profiles')
        .select('avatar_url,cover_url')
        .eq('id', me)
        .single();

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
      final url =
          await _upload(me, 'avatar', e.avatarBytes!, e.avatarMime ?? 'image/jpeg');
      data['avatar_url'] = url;
      meta['avatar'] = url;
      staleAvatar = _nz(old['avatar_url']);
    } else if (e.removeAvatar) {
      data['avatar_url'] = null;
      meta['avatar'] = '';
      staleAvatar = _nz(old['avatar_url']);
    }

    if (e.coverBytes != null) {
      data['cover_url'] =
          await _upload(me, 'cover', e.coverBytes!, e.coverMime ?? 'image/jpeg');
      staleCover = _nz(old['cover_url']);
    } else if (e.removeCover) {
      data['cover_url'] = null;
      staleCover = _nz(old['cover_url']);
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
