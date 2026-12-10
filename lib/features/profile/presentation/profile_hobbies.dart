import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/icons/app_icons.dart';
import '../../../core/theme/theme_x.dart';

/// الهوايات المتاحة بأيقونات التطبيق.
const kHobbies = <String, IconData>{
  'القراءة': Icons.menu_book_rounded,
  'الكتابة': Icons.notes_rounded,
  'التعلّم': Icons.school_rounded,
  'الرياضة': Icons.fitness_center_rounded,
  'كرة القدم': Icons.sports_soccer_rounded,
  'المشي والرحلات': Icons.hiking_rounded,
  'الدراجات': Icons.directions_bike_rounded,
  'الطبخ': Icons.restaurant_rounded,
  'القهوة': Icons.local_cafe_rounded,
  'الألعاب': Icons.sports_esports_rounded,
  'الحيوانات': Icons.pets_rounded,
  'الزراعة': Icons.eco_rounded,
  'الطبيعة': Icons.park_rounded,
  'التسوق': Icons.shopping_bag_rounded,
  'الأعمال': Icons.work_rounded,
  'الابتكار': Icons.lightbulb_rounded,
};

final userHobbiesProvider =
    FutureProvider.autoDispose.family<List<String>, String>((ref, id) async {
  try {
    final r = await Supabase.instance.client
        .from('profiles')
        .select('hobbies')
        .eq('id', id)
        .single();
    return [
      for (final h in (r['hobbies'] as List? ?? const []))
        if (kHobbies.containsKey(h)) h as String
    ];
  } catch (_) {
    return const []; // قبل تشغيل update24.sql أو في الوضع التجريبي
  }
});

class HobbyChips extends StatelessWidget {
  const HobbyChips(this.items, {super.key});

  final List<String> items;

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final h in items)
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: context.colors.primary.withAlpha(24),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                AppIcon(kHobbies[h]!,
                    size: 16, color: context.colors.primary),
                const SizedBox(width: 6),
                Text(h,
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w900)),
              ]),
            ),
        ],
      );
}

/// اختيار هواياتي وحفظها.
Future<void> editHobbies(
    BuildContext context, WidgetRef ref, String userId) async {
  final messenger = ScaffoldMessenger.of(context);
  final container = ProviderScope.containerOf(context);
  final selected = {...?ref.read(userHobbiesProvider(userId)).valueOrNull};
  final save = await showModalBottomSheet<bool>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => StatefulBuilder(
      builder: (ctx, set) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Wrap(spacing: 8, children: [
              for (final e in kHobbies.entries)
                FilterChip(
                  avatar: AppIcon(e.value, size: 16),
                  label: Text(e.key),
                  showCheckmark: false,
                  selected: selected.contains(e.key),
                  onSelected: (v) => set(() =>
                      v ? selected.add(e.key) : selected.remove(e.key)),
                ),
            ]),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('حفظ'),
            ),
          ]),
        ),
      ),
    ),
  );
  if (save != true) return;
  try {
    await Supabase.instance.client
        .from('profiles')
        .update({'hobbies': selected.toList()}).eq('id', userId);
    container.invalidate(userHobbiesProvider(userId));
  } catch (_) {
    messenger.showSnackBar(
        const SnackBar(content: Text('تعذّر حفظ الهوايات')));
  }
}
