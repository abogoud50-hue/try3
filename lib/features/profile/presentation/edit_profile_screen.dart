import 'package:cached_network_image/cached_network_image.dart';
import '../../../core/config/features.dart';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/theme_x.dart';
import '../../../core/utils/name_rules.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../data/models/app_user.dart';
import '../../../data/models/profile_data.dart';
import '../../../data/providers.dart';
import '../../../core/icons/app_icons.dart';

const _maxImageBytes = 5 * 1024 * 1024;

class EditProfileScreen extends ConsumerStatefulWidget {
  const EditProfileScreen({super.key});

  @override
  ConsumerState<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends ConsumerState<EditProfileScreen> {
  final _name = TextEditingController();
  final _bio = TextEditingController();
  final _location = TextEditingController();

  ProfileData? _orig;
  Uint8List? _avatar;
  Uint8List? _cover;
  String _avatarMime = 'image/jpeg';
  String _coverMime = 'image/jpeg';
  bool _removeAvatar = false;
  bool _removeCover = false;
  bool _saving = false;
  bool _loadFailed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    _bio.dispose();
    _location.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final p = await ref.read(myProfileProvider.future);
      if (!mounted) return;
      setState(() {
        _orig = p;
        _name.text = p.user.name;
        _bio.text = p.user.bio;
        _location.text = p.location;
      });
    } catch (_) {
      if (mounted) setState(() => _loadFailed = true);
    }
  }

  static String _mimeOf(XFile x) {
    final m = x.mimeType;
    if (m != null && m.startsWith('image/')) return m;
    final n = x.name.toLowerCase();
    if (n.endsWith('.png')) return 'image/png';
    if (n.endsWith('.webp')) return 'image/webp';
    if (n.endsWith('.gif')) return 'image/gif';
    return 'image/jpeg';
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _pick({required bool avatar}) async {
    try {
      final x = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: avatar ? 900 : 1800,
        imageQuality: 85,
      );
      if (x == null) return;
      final bytes = await x.readAsBytes();
      if (bytes.length > _maxImageBytes) {
        _toast('الصورة كبيرة (الحد الأقصى ٥ ميجا)');
        return;
      }
      if (!mounted) return;
      setState(() {
        if (avatar) {
          _avatar = bytes;
          _avatarMime = _mimeOf(x);
          _removeAvatar = false;
        } else {
          _cover = bytes;
          _coverMime = _mimeOf(x);
          _removeCover = false;
        }
      });
    } catch (_) {
      _toast('تعذّر اختيار الصورة');
    }
  }

  Future<void> _save() async {
    final orig = _orig;
    if (orig == null || _saving) return;

    final name = _name.text.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (name != orig.user.name) {
      final err = validateFullName(name);
      if (err != null) {
        _toast(err);
        return;
      }
    }
    final bio = _bio.text.trim();
    final location = _location.text.trim();

    final edit = ProfileEdit(
      name: name != orig.user.name ? name : null,
      bio: bio != orig.user.bio ? bio : null,
      location: location != orig.location ? location : null,
      avatarBytes: _avatar,
      avatarMime: _avatarMime,
      removeAvatar: _removeAvatar,
      coverBytes: _cover,
      coverMime: _coverMime,
      removeCover: _removeCover,
    );

    setState(() => _saving = true);
    try {
      await ref.read(profileRepositoryProvider).update(edit);
      // يُعاد بناء المستخدم الحالي والملف الشخصي من جديد
      ref.invalidate(userRepositoryProvider);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      var msg = e.toString().replaceAll('\n', ' ');
      if (msg.length > 140) msg = '${msg.substring(0, 140)}…';
      _toast('تعذّر الحفظ: $msg');
    }
  }

  @override
  Widget build(BuildContext context) {
    final orig = _orig;
    final bg = Theme.of(context).scaffoldBackgroundColor;

    return Scaffold(
      appBar: AppBar(
        title: const Text('تعديل الملف الشخصي'),
        actions: [
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            child: _saving
                ? const Center(
                    child: SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.5),
                    ),
                  )
                : TextButton(
                    onPressed: orig == null ? null : _save,
                    child: const Text('حفظ',
                        style: TextStyle(fontWeight: FontWeight.w800)),
                  ),
          ),
        ],
      ),
      body: orig == null
          ? Center(
              child: _loadFailed
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('تعذّر تحميل بياناتك'),
                        TextButton(
                          onPressed: () {
                            setState(() => _loadFailed = false);
                            _load();
                          },
                          child: const Text('إعادة المحاولة'),
                        ),
                      ],
                    )
                  : const CircularProgressIndicator(),
            )
          : ListView(
              padding: EdgeInsets.zero,
              children: [
                SizedBox(
                  height: 198,
                  child: Stack(
                    children: [
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        height: 150,
                        child: _coverPreview(orig),
                      ),
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        height: 150,
                        child: Center(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _OverlayButton(
                                icon: Icons.photo_camera_outlined,
                                onTap: () => _pick(avatar: false),
                              ),
                              if (_cover != null ||
                                  (!_removeCover && orig.coverUrl != null)) ...[
                                const SizedBox(width: 12),
                                _OverlayButton(
                                  icon: Icons.close_rounded,
                                  onTap: () => setState(() {
                                    _cover = null;
                                    _removeCover = true;
                                  }),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      PositionedDirectional(
                        top: 106,
                        start: 16,
                        child: GestureDetector(
                          onTap: () => _pick(avatar: true),
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                                shape: BoxShape.circle, color: bg),
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                _avatarPreview(orig.user),
                                Container(
                                  width: 84,
                                  height: 84,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Colors.black.withOpacity(0.38),
                                  ),
                                  child: const AppIcon(Icons.photo_camera_outlined,
                                      color: Colors.white),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (_avatar != null ||
                    (!_removeAvatar && orig.user.avatarUrl != null))
                  Padding(
                    padding: const EdgeInsetsDirectional.only(start: 16),
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton(
                        onPressed: () => setState(() {
                          _avatar = null;
                          _removeAvatar = true;
                        }),
                        child: const Text('إزالة الصورة الشخصية'),
                      ),
                    ),
                  )
                else
                  const SizedBox(height: 4),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
                  child: Column(
                    children: [
                      TextField(
                        controller: _name,
                        maxLength: 56,
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(
                              RegExp(r'[ء-يA-Za-z ]')),
                        ],
                        decoration: const InputDecoration(labelText: 'الاسم'),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _bio,
                        maxLength: 160,
                        maxLines: 4,
                        minLines: 2,
                        decoration:
                            const InputDecoration(labelText: 'النبذة التعريفية'),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _location,
                        maxLength: 60,
                        decoration: const InputDecoration(
                          labelText: 'الموقع',
                          prefixIcon: AppIcon(Icons.location_on_outlined),
                        ),
                      ),
                      if (kShowHandle) ...[
                      const SizedBox(height: 4),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(
                          'اليوزر: @${orig.user.handle} (لا يمكن تغييره)',
                          style: TextStyle(color: context.muted),
                        ),
                      ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  Widget _coverPreview(ProfileData orig) {
    final fallback = DecoratedBox(
      decoration: BoxDecoration(gradient: context.brand),
    );
    if (_cover != null) return Image.memory(_cover!, fit: BoxFit.cover);
    final url = orig.coverUrl;
    if (_removeCover || url == null) return fallback;
    return Image(image: CachedNetworkImageProvider(url),
        fit: BoxFit.cover, errorBuilder: (_, __, ___) => fallback);
  }

  Widget _avatarPreview(AppUser user) {
    const size = 84.0;
    if (_avatar != null) {
      return ClipOval(
        child: Image.memory(_avatar!,
            width: size, height: size, fit: BoxFit.cover),
      );
    }
    if (_removeAvatar) {
      return UserAvatar(
        user: AppUser(
          id: user.id,
          name: user.name,
          handle: user.handle,
          colorValue: user.colorValue,
        ),
        radius: size / 2,
      );
    }
    return UserAvatar(user: user, radius: size / 2);
  }
}

class _OverlayButton extends StatelessWidget {
  const _OverlayButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.black.withOpacity(0.5),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 46,
            height: 46,
            child: AppIcon(icon, color: Colors.white),
          ),
        ),
      );
}
