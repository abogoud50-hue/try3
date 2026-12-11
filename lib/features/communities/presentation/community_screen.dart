import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/theme_x.dart';
import '../../../core/utils/arabic_numbers.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../data/models/app_user.dart';
import '../../../data/models/community.dart';
import '../../../data/models/community_group.dart';
import '../../../data/providers.dart';
import 'group_screen.dart';

void _toast(BuildContext context, String msg) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(msg)));

/// صفحة المجتمع: وصفه، الانضمام إليه، ومجموعاته المتخصصة.
class CommunityScreen extends ConsumerWidget {
  const CommunityScreen({super.key, required this.community});

  final Community community;

  void _refresh(WidgetRef ref) {
    ref.invalidate(communityGroupsProvider(community.id));
    ref.invalidate(communityMemberProvider(community.id));
    ref.invalidate(exploreCommunitiesProvider);
  }

  Future<void> _toggleMembership(
      BuildContext context, WidgetRef ref, bool member) async {
    try {
      await ref
          .read(communityRepositoryProvider)
          .setMembership(community.id, !member);
    } catch (e) {
      if (context.mounted) {
        _toast(
            context,
            '$e'.contains('owner_of_group')
                ? 'أنت مالك مجموعة هنا، احذفها قبل مغادرة المجتمع'
                : 'تعذّرت العملية');
      }
    }
    _refresh(ref);
  }

  Future<void> _create(BuildContext context, WidgetRef ref) async {
    final result = await showGroupFormSheet(context);
    if (result == null) return;
    try {
      await ref.read(communityRepositoryProvider).createGroup(community.id,
          name: result.name,
          description: result.description,
          privacy: result.privacy);
    } catch (_) {
      if (context.mounted) _toast(context, 'تعذّر إنشاء المجموعة');
    }
    _refresh(ref);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = community;
    final member = ref.watch(communityMemberProvider(c.id)).valueOrNull ?? false;
    final groups = ref.watch(communityGroupsProvider(c.id));

    return Scaffold(
      appBar: AppBar(title: Text(c.name)),
      floatingActionButton: member
          ? FloatingActionButton.extended(
              onPressed: () => _create(context, ref),
              icon: const Icon(Icons.group_add_rounded),
              label: const Text('مجموعة جديدة'),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: () async => _refresh(ref),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 120),
          children: [
            Row(children: [
              CircleAvatar(
                radius: 32,
                backgroundColor: context.colors.primary.withAlpha(28),
                child: Icon(Icons.groups_2_rounded,
                    size: 32, color: context.colors.primary),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text('${toArabicDigits(c.members)} عضو',
                    style: TextStyle(color: context.muted)),
              ),
              member
                  ? OutlinedButton(
                      onPressed: () => _toggleMembership(context, ref, true),
                      child: const Text('مغادرة'))
                  : FilledButton(
                      onPressed: () => _toggleMembership(context, ref, false),
                      child: const Text('انضمام')),
            ]),
            if (c.description.isNotEmpty) ...[
              const SizedBox(height: 14),
              Text(c.description),
            ],
            const SizedBox(height: 22),
            Text('المجموعات',
                style: context.textStyles.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w900)),
            if (!member)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('انضم إلى المجتمع لتنضم إلى مجموعاته وتنشئ مجموعاتك',
                    style: TextStyle(color: context.muted)),
              ),
            const SizedBox(height: 8),
            groups.when(
 skipLoadingOnReload: true,
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 40),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (e, _) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 32),
                child: Center(
                    child: Text('تعذّر تحميل المجموعات',
                        style: TextStyle(color: context.muted))),
              ),
              data: (list) => list.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 32),
                      child: Center(
                          child: Text('لا توجد مجموعات بعد',
                              style: TextStyle(color: context.muted))),
                    )
                  : Column(children: [
                      for (final g in list)
                        _GroupTile(
                          community: c,
                          group: g,
                          communityMember: member,
                          onChanged: () => _refresh(ref),
                        ),
                    ]),
            ),
          ],
        ),
      ),
    );
  }
}

class _GroupTile extends ConsumerWidget {
  const _GroupTile({
    required this.community,
    required this.group,
    required this.communityMember,
    required this.onChanged,
  });

  final Community community;
  final CommunityGroup group;
  final bool communityMember;
  final VoidCallback onChanged;

  Future<void> _run(BuildContext context, Future<void> Function() job) async {
    try {
      await job();
    } catch (_) {
      if (context.mounted) _toast(context, 'تعذّرت العملية');
    }
    onChanged();
  }

  Future<void> _edit(BuildContext context, WidgetRef ref) async {
    final r = await showGroupFormSheet(context, initial: group);
    if (r == null) return;
    await _run(
        context,
        () => ref.read(communityRepositoryProvider).updateGroup(group.id,
            name: r.name, description: r.description, privacy: r.privacy));
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف المجموعة'),
        content: Text('سيُحذف «${group.name}» ولا يمكن التراجع.'),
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
    await _run(context,
        () => ref.read(communityRepositoryProvider).deleteGroup(group.id));
  }

  Future<void> _requests(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _RequestsSheet(group: group),
    );
    onChanged();
  }

  Widget _action(BuildContext context, WidgetRef ref) {
    final repo = ref.read(communityRepositoryProvider);
    if (group.isOwner) {
      return PopupMenuButton<String>(
        onSelected: (v) {
          switch (v) {
            case 'edit':
              _edit(context, ref);
            case 'requests':
              _requests(context);
            case 'delete':
              _delete(context, ref);
          }
        },
        itemBuilder: (_) => [
          const PopupMenuItem(value: 'edit', child: Text('تعديل المجموعة')),
          if (group.privacy == GroupPrivacy.private)
            PopupMenuItem(
                value: 'requests',
                child: Text(group.pendingRequests > 0
                    ? 'طلبات الانضمام (${toArabicDigits(group.pendingRequests)})'
                    : 'طلبات الانضمام')),
          const PopupMenuItem(value: 'delete', child: Text('حذف المجموعة')),
        ],
      );
    }
    switch (group.status) {
      case GroupStatus.member:
        return OutlinedButton(
            onPressed: () => _run(context, () => repo.leaveGroup(group.id)),
            child: const Text('مغادرة'));
      case GroupStatus.pending:
        return OutlinedButton(
            onPressed: () => _run(context, () => repo.leaveGroup(group.id)),
            child: const Text('إلغاء الطلب'));
      case GroupStatus.none:
        return FilledButton(
            onPressed: communityMember
                ? () => _run(context, () => repo.joinGroup(group.id))
                : null,
            child: Text(
                group.privacy == GroupPrivacy.public ? 'انضمام' : 'طلب انضمام'));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final g = group;
    final isPrivate = g.privacy == GroupPrivacy.private;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 0,
      color: context.colors.primary.withAlpha(10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () async {
          await Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) =>
                  GroupScreen(community: community, groupId: g.id)));
          onChanged();
        },
        child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
        child: Row(children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Flexible(
                    child: Text(g.name,
                        style: const TextStyle(
                            fontWeight: FontWeight.w800, fontSize: 16)),
                  ),
                  const SizedBox(width: 6),
                  Icon(isPrivate ? Icons.lock_outline : Icons.public,
                      size: 15, color: context.muted),
                ]),
                const SizedBox(height: 2),
                Text(
                  '${g.privacy.label} • ${toArabicDigits(g.members)} عضو'
                  '${g.isOwner && g.pendingRequests > 0 ? ' • ${toArabicDigits(g.pendingRequests)} طلب معلّق' : ''}',
                  style: TextStyle(color: context.muted, fontSize: 12.5),
                ),
                if (g.description.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(g.description, maxLines: 2, overflow: TextOverflow.ellipsis),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          _action(context, ref),
        ]),
        ),
      ),
    );
  }
}

class GroupFormResult {
  const GroupFormResult(this.name, this.description, this.privacy);
  final String name;
  final String description;
  final GroupPrivacy privacy;
}

/// نموذج إنشاء مجموعة أو تعديلها (الاسم، الوصف، الخصوصية).
Future<GroupFormResult?> showGroupFormSheet(BuildContext context,
    {CommunityGroup? initial}) {
  return showModalBottomSheet<GroupFormResult>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _GroupForm(initial: initial),
  );
}

class _GroupForm extends StatefulWidget {
  const _GroupForm({this.initial});
  final CommunityGroup? initial;

  @override
  State<_GroupForm> createState() => _GroupFormState();
}

class _GroupFormState extends State<_GroupForm> {
  late final _name = TextEditingController(text: widget.initial?.name ?? '');
  late final _desc =
      TextEditingController(text: widget.initial?.description ?? '');
  late GroupPrivacy _privacy = widget.initial?.privacy ?? GroupPrivacy.public;

  @override
  void dispose() {
    _name.dispose();
    _desc.dispose();
    super.dispose();
  }

  bool get _valid => _name.text.trim().length >= 2;

  @override
  Widget build(BuildContext context) {
    final editing = widget.initial != null;
    return Padding(
      padding: EdgeInsets.fromLTRB(
          24, 4, 24, 24 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(editing ? 'تعديل المجموعة' : 'مجموعة جديدة',
                style: context.textStyles.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 16),
            TextField(
              controller: _name,
              maxLength: 60,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(labelText: 'اسم المجموعة'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _desc,
              maxLength: 300,
              maxLines: 3,
              decoration:
                  const InputDecoration(labelText: 'الوصف (اختياري)'),
            ),
            const SizedBox(height: 8),
            Text('الخصوصية',
                style: const TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            SegmentedButton<GroupPrivacy>(
              segments: [
                for (final p in GroupPrivacy.values)
                  ButtonSegment(value: p, label: Text(p.label)),
              ],
              selected: {_privacy},
              onSelectionChanged: (s) => setState(() => _privacy = s.first),
            ),
            const SizedBox(height: 6),
            Text(_privacy.hint, style: TextStyle(color: context.muted)),
            if (editing &&
                widget.initial!.privacy == GroupPrivacy.private &&
                _privacy == GroupPrivacy.public)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('التحويل إلى «عامة» يقبل الطلبات المعلّقة تلقائيًا',
                    style: TextStyle(color: context.muted)),
              ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _valid
                    ? () => Navigator.pop(
                        context,
                        GroupFormResult(
                            _name.text.trim(), _desc.text.trim(), _privacy))
                    : null,
                child: Text(editing ? 'حفظ' : 'إنشاء'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RequestsSheet extends ConsumerStatefulWidget {
  const _RequestsSheet({required this.group});
  final CommunityGroup group;

  @override
  ConsumerState<_RequestsSheet> createState() => _RequestsSheetState();
}

class _RequestsSheetState extends ConsumerState<_RequestsSheet> {
  List<AppUser>? _users;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final u = await ref
          .read(communityRepositoryProvider)
          .groupRequests(widget.group.id);
      if (mounted) setState(() => _users = u);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _respond(AppUser u, bool accept) async {
    try {
      await ref
          .read(communityRepositoryProvider)
          .respondRequest(widget.group.id, u.id, accept);
      if (mounted) setState(() => _users = _users!.where((x) => x.id != u.id).toList());
    } catch (_) {
      if (mounted) _toast(context, 'تعذّرت العملية');
    }
  }

  @override
  Widget build(BuildContext context) {
    final users = _users;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.7),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text('طلبات الانضمام إلى «${widget.group.name}»',
                    style: context.textStyles.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w800)),
              ),
            ),
            if (_failed)
              Padding(
                padding: const EdgeInsets.all(32),
                child: Text('تعذّر تحميل الطلبات',
                    style: TextStyle(color: context.muted)),
              )
            else if (users == null)
              const Padding(
                padding: EdgeInsets.all(32),
                child: CircularProgressIndicator(),
              )
            else if (users.isEmpty)
              Padding(
                padding: const EdgeInsets.all(32),
                child: Text('لا توجد طلبات معلّقة',
                    style: TextStyle(color: context.muted)),
              )
            else
              Flexible(
                child: ListView(shrinkWrap: true, children: [
                  for (final u in users)
                    ListTile(
                      leading: UserAvatar(user: u),
                      title: Text(u.name,
                          style: const TextStyle(fontWeight: FontWeight.w800)),
                      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                        IconButton(
                          tooltip: 'رفض',
                          onPressed: () => _respond(u, false),
                          icon: const Icon(Icons.close_rounded),
                        ),
                        IconButton(
                          tooltip: 'قبول',
                          onPressed: () => _respond(u, true),
                          icon: Icon(Icons.check_rounded,
                              color: context.colors.primary),
                        ),
                      ]),
                    ),
                ]),
              ),
          ],
        ),
      ),
    );
  }
}
