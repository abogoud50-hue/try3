import 'dart:typed_data';

import 'app_user.dart';

/// بيانات صفحة الملف الشخصي كاملة.
class ProfileData {
  const ProfileData({
    required this.user,
    this.coverUrl,
    this.location = '',
    this.birthDate,
    this.joinedAt,
    this.followers = 0,
    this.following = 0,
    this.postsCount = 0,
    this.friendsCount = 0,
    this.isPrivate = false,
    this.locked = false,
    this.friendState = 'none',
    this.isFollowing = false,
    this.avatarVisibility = 'public',
    this.coverVisibility = 'public',
  });

  final AppUser user;
  final String? coverUrl;
  final String location;
  final DateTime? birthDate;
  final DateTime? joinedAt;
  final int followers;
  final int following;
  final int postsCount;
  final int friendsCount;
  final bool isPrivate;

  /// حساب خاص ولست صديقاً: المحتوى مخفي.
  final bool locked;

  /// none | pending_out | pending_in | friends | self
  final String friendState;
  final bool isFollowing;
  final String avatarVisibility; // public | friends
  final String coverVisibility; // public | friends
}

/// التعديلات المطلوب حفظها (null = بدون تغيير).
class ProfileEdit {
  const ProfileEdit({
    this.name,
    this.bio,
    this.location,
    this.avatarBytes,
    this.avatarMime,
    this.removeAvatar = false,
    this.coverBytes,
    this.coverMime,
    this.removeCover = false,
  });

  final String? name;
  final String? bio;
  final String? location;
  final Uint8List? avatarBytes;
  final String? avatarMime;
  final bool removeAvatar;
  final Uint8List? coverBytes;
  final String? coverMime;
  final bool removeCover;
}
