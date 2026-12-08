import 'package:flutter/material.dart';
import '../../../core/widgets/motion.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../app_studio.dart';
import '../../../core/config/supabase_config.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/theme_x.dart';
import '../../../data/models/post.dart';
import '../../../data/providers.dart';
import 'widgets/post_card.dart';

/// صفحة المنشور عبر الرابط: تعمل للزائر (قراءة فقط مع دعوة للتسجيل)
/// وللمستخدم المسجّل (تفاعل كامل).
class PostLinkScreen extends ConsumerStatefulWidget {
  const PostLinkScreen({super.key, required this.postId});

  final String postId;

  @override
  ConsumerState<PostLinkScreen> createState() => _PostLinkScreenState();
}

class _PostLinkScreenState extends ConsumerState<PostLinkScreen> {
  Post? _post;
  bool _loading = true;
  bool _showBanner = true;

  bool get _loggedIn =>
      !SupabaseConfig.isConfigured ||
      Supabase.instance.client.auth.currentSession != null;

  @override
  void initState() {
    super.initState();
    if (_loggedIn) PendingLink.value = null;
    _load();
  }

  Future<void> _load() async {
    try {
      final repo = ref.read(socialRepositoryProvider);
      final p = _loggedIn
          ? await repo.postById(widget.postId)
          : await repo.publicPost(widget.postId);
      if (mounted) setState(() => _post = p);
    } catch (_) {
      // يبقى _post فارغاً فتظهر رسالة «غير متاح»
    }
    if (mounted) setState(() => _loading = false);
  }

  void _react(String? r, int level) {
    final p = _post;
    if (p == null) return;
    setState(() => _post = p.withReaction(r, level));
    ref.read(socialRepositoryProvider).setReaction(p.id, r, level: level).catchError((_) {});
  }

  void _toAuth({required bool login}) {
    PendingLink.value = '${AppRoutes.post}/${widget.postId}';
    context.go(login ? '${AppRoutes.auth}?login=1' : AppRoutes.welcome);
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(_loggedIn ? AppRoutes.home : AppRoutes.welcome);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _post;
    return Scaffold(
      appBar: AppBar(
        title: const Text('منشور'),
        leading: IconButton(
          icon: Icon(context.canPop()
              ? Icons.arrow_back_rounded
              : Icons.home_rounded),
          onPressed: _back,
        ),
      ),
      body: _loading
          ? const SingleChildScrollView(
              physics: NeverScrollableScrollPhysics(),
              padding: EdgeInsets.only(top: 12),
              child: PostSkeletonList(count: 1),
            )
          : p == null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Text(
                      _loggedIn
                          ? 'هذا المنشور غير متاح أو تم حذفه'
                          : 'هذا المنشور غير متاح أو خاص. سجّل الدخول لعرضه إن كان متاحاً لك.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: context.muted),
                    ),
                  ),
                )
              : ListView(
                  children: [
                    _loggedIn
                        ? PostCard(post: p, onReact: _react)
                        : GestureDetector(
                            onTap: () => setState(() => _showBanner = true),
                            child: AbsorbPointer(
                              child: PostCard(post: p, onReact: (_, __) {}),
                            ),
                          ),
                  ],
                ),
      bottomNavigationBar: _loggedIn || !_showBanner
          ? null
          : SafeArea(
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                decoration: BoxDecoration(
                  color: context.colors.surface,
                  border: Border(top: BorderSide(color: context.hairline)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                        'انضم إلى ${AppStudio.config.value.appName} للتفاعل مع هذا المنشور',
                        style: const TextStyle(
                            fontWeight: FontWeight.w800, fontSize: 15)),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton(
                            onPressed: () => _toAuth(login: false),
                            child: const Text('إنشاء حساب'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => _toAuth(login: true),
                            child: const Text('تسجيل الدخول'),
                          ),
                        ),
                      ],
                    ),
                    TextButton(
                      onPressed: () => setState(() => _showBanner = false),
                      child: const Text('لاحقاً'),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
