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
  });

  final AppUser user;
  final String? coverUrl;
  final String location;
  final DateTime? birthDate;
  final DateTime? joinedAt;
  final int followers;
  final int following;
  final int postsCount;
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
