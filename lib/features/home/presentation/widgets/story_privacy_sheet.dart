import '../../../../core/config/features.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/icons/app_icons.dart';
import '../../../../core/theme/theme_x.dart';
import '../../../../core/utils/arabic_numbers.dart';
import '../../../../core/widgets/user_avatar.dart';
import '../../../../data/models/app_user.dart';
import '../../../../data/models/story.dart';
import '../../../../data/providers.dart';

/// خصوصية القصص: عامة (متابعون/أصدقاء/مخصص) + مخصص + استثناءات + المخفية.
Future<void> showStoryPrivacySheet(BuildContext context) {
  return showModalBottomSheet<void>(
      useRootNavigator: true,
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => const _StoryPrivacySheet(),
  );
}

class _StoryPrivacySheet extends ConsumerStatefulWidget {
  const _StoryPrivacySheet();

  @override
  ConsumerState<_StoryPrivacySheet> createState() => _StoryPrivacySheetState();
}

class _StoryPrivacySheetState extends ConsumerState<_StoryPrivacySheet> {
  StoryPrivacy? _p;
  List<AppUser> _hidden = const [];
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final repo = ref.read(socialRepositoryProvider);
      final p = await repo.storyPrivacy();
      final h = await repo.hiddenStoryUsers();
      if (!mounted) return;
      setState(() {
        _p = p;
        _hidden = h;
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _toast(String msg) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  Future<void> _setMode(String mode) async {
    final p = _p;
    if (p == null || p.mode == mode) return;
    final old = p;
    setState(() => _p = StoryPrivacy(
        mode: mode, allowed: p.allowed, excluded: p.excluded));
    try {
      await ref.read(socialRepositoryProvider).setStoryMode(mode);
    } catch (_) {
      if (mounted) setState(() => _p = old);
      _toast('تعذّر حفظ الخصوصية. تأكد من تشغيل update9.sql');
    }
  }

  Future<void> _pickAllowed() async {
    final p = _p!;
    final res = await showPeoplePicker(
      context,
      title: 'من يرى قصصي',
      subtitle: 'يرى قصصك هؤلاء فقط عندما يكون الوضع «أشخاص محددون».',
      initial: p.allowed,
    );
    if (res == null) return;
    try {
      await ref
          .read(socialRepositoryProvider)
          .setStoryAllowed([for (final u in res) u.id]);
      if (mounted) {
        setState(() => _p = StoryPrivacy(
            mode: p.mode, allowed: res, excluded: p.excluded));
      }
    } catch (_) {
      _toast('تعذّر حفظ القائمة');
    }
  }

  Future<void> _pickExcluded() async {
    final p = _p!;
    final res = await showPeoplePicker(
      context,
      title: 'استثناء أشخاص',
      subtitle: 'لن يرى هؤلاء قصصك مهما كان الوضع المختار.',
      initial: p.excluded,
    );
    if (res == null) return;
    try {
      await ref
          .read(socialRepositoryProvider)
          .setStoryExcluded([for (final u in res) u.id]);
      if (mounted) {
        setState(() => _p = StoryPrivacy(
            mode: p.mode, allowed: p.allowed, excluded: res));
      }
    } catch (_) {
      _toast('تعذّر حفظ القائمة');
    }
  }

  Future<void> _unhide(AppUser u) async {
    try {
      await ref.read(socialRepositoryProvider).setStoriesHidden(u.id, false);
      ref.invalidate(storiesProvider);
      if (mounted) setState(() => _hidden = [..._hidden.where((x) => x.id != u.id)]);
    } catch (_) {
      _toast('تعذّر إظهار القصص');
    }
  }

  Widget _modeTile(String mode, IconData icon, String title, String sub) {
    final selected = _p!.mode == mode;
    final cs = Theme.of(context).colorScheme;
    return ListTile(
      leading: AppIcon(icon, color: selected ? cs.primary : null),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
      subtitle: Text(sub),
      trailing: AppIcon(
        selected
            ? Icons.radio_button_checked_rounded
            : Icons.radio_button_unchecked_rounded,
        color: selected ? cs.primary : context.hairline,
      ),
      onTap: () => _setMode(mode),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = _p;
    return SafeArea(
      child: p == null
          ? SizedBox(
              height: 200,
              child: Center(
                child: _failed
                    ? const Text('تعذّر تحميل الإعدادات')
                    : const CircularProgressIndicator(),
              ),
            )
          : ListView(
              shrinkWrap: true,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: Text('خصوصية القصص',
                      style: context.textStyles.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w800)),
                ),
                _modeTile('followers', Icons.people_outline_rounded, 'المتابعون',
                    'كل من يتابعك ويحق له رؤية حسابك'),
                _modeTile('friends', Icons.group_rounded, 'الأصدقاء فقط',
                    'المتابعة المتبادلة فقط'),
                _modeTile('custom', Icons.tune_rounded, 'أشخاص محددون',
                    'تختار بنفسك من يرى قصصك'),
                const Divider(),
                if (p.mode == 'custom')
                  ListTile(
                    leading: const AppIcon(Icons.person_add_alt_1_rounded),
                    title: const Text('اختيار من يرى قصصي'),
                    subtitle: Text('${toArabicDigits(p.allowed.length)} شخص'),
                    trailing: const AppIcon(Icons.chevron_left_rounded),
                    onTap: _pickAllowed,
                  ),
                ListTile(
                  leading: const AppIcon(Icons.person_off_outlined),
                  title: const Text('استثناء أشخاص'),
                  subtitle: Text(
                      '${toArabicDigits(p.excluded.length)} شخص لا يرون قصصك'),
                  trailing: const AppIcon(Icons.chevron_left_rounded),
                  onTap: _pickExcluded,
                ),
                if (_hidden.isNotEmpty) ...[
                  const Divider(),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
                    child: Text('قصص أخفيتها',
                        style: context.textStyles.titleSmall
                            ?.copyWith(fontWeight: FontWeight.w800)),
                  ),
                  for (final u in _hidden)
                    ListTile(
                      leading: UserAvatar(user: u, radius: 20),
                      title: Text(u.name),
                      trailing: TextButton(
                        onPressed: () => _unhide(u),
                        child: const Text('إظهار'),
                      ),
                    ),
                ],
                const SizedBox(height: 12),
              ],
            ),
    );
  }
}

/// منتقي أشخاص: يعرض متابعيك افتراضياً، ويبحث باليوزر أو الاسم.
Future<List<AppUser>?> showPeoplePicker(
  BuildContext context, {
  required String title,
  required String subtitle,
  required List<AppUser> initial,
}) {
  return showModalBottomSheet<List<AppUser>>(
      useRootNavigator: true,
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) =>
        _PeoplePicker(title: title, subtitle: subtitle, initial: initial),
  );
}

class _PeoplePicker extends ConsumerStatefulWidget {
  const _PeoplePicker({
    required this.title,
    required this.subtitle,
    required this.initial,
  });

  final String title;
  final String subtitle;
  final List<AppUser> initial;

  @override
  ConsumerState<_PeoplePicker> createState() => _PeoplePickerState();
}

class _PeoplePickerState extends ConsumerState<_PeoplePicker> {
  final _q = TextEditingController();
  final Map<String, AppUser> _selected = {};
  List<AppUser> _shown = const [];
  List<AppUser> _followers = const [];
  bool _loading = true;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    for (final u in widget.initial) {
      _selected[u.id] = u;
    }
    _loadFollowers();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _q.dispose();
    super.dispose();
  }

  Future<void> _loadFollowers() async {
    try {
      final f = await ref.read(profileRepositoryProvider).followers();
      if (!mounted) return;
      setState(() {
        _followers = f;
        _shown = f;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _onChanged(String v) {
    _debounce?.cancel();
    final q = v.trim();
    if (q.isEmpty) {
      setState(() => _shown = _followers);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      try {
        final r = await ref.read(searchRepositoryProvider).people(q);
        if (mounted) setState(() => _shown = r);
      } catch (_) {}
    });
  }

  void _toggle(AppUser u) {
    setState(() {
      if (_selected.containsKey(u.id)) {
        _selected.remove(u.id);
      } else {
        _selected[u.id] = u;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.75,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(widget.title,
                            style: context.textStyles.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w800)),
                        const SizedBox(height: 2),
                        Text(widget.subtitle,
                            style: context.textStyles.bodySmall),
                      ],
                    ),
                  ),
                  FilledButton(
                    style: FilledButton.styleFrom(minimumSize: const Size(80, 42)),
                    onPressed: () =>
                        Navigator.pop(context, _selected.values.toList()),
                    child: Text('تم (${toArabicDigits(_selected.length)})'),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                controller: _q,
                onChanged: _onChanged,
                decoration: const InputDecoration(
                  hintText: 'ابحث باليوزر أو الاسم',
                  prefixIcon: Icon(Icons.search_rounded),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _shown.isEmpty
                      ? const Center(child: Text('لا توجد نتائج'))
                      : ListView.builder(
                          itemCount: _shown.length,
                          itemBuilder: (context, i) {
                            final u = _shown[i];
                            final on = _selected.containsKey(u.id);
                            return ListTile(
                              leading: UserAvatar(user: u, radius: 20),
                              title: Text(u.name),
                              subtitle: !kShowHandle ? null : Text('@${u.handle}'),
                              trailing: Icon(
                                on
                                    ? Icons.check_circle_rounded
                                    : Icons.circle_outlined,
                                color: on
                                    ? Theme.of(context).colorScheme.primary
                                    : context.hairline,
                              ),
                              onTap: () => _toggle(u),
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }
}
