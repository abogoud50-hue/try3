import '../../../core/config/features.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/open_profile.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/theme_x.dart';
import '../../../core/utils/arabic_numbers.dart';
import '../../../core/utils/ui.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../data/models/app_user.dart';
import '../../../data/models/trending_topic.dart';
import '../../../data/providers.dart';
import '../../home/application/feed_notifier.dart';
import '../../../core/icons/app_icons.dart';

const _categories = [
  'للجميع',
  'رياضة ⚽',
  'تقنية 💻',
  'سفر ✈️',
  'طبخ 🍳',
  'فن 🎨',
  'ألعاب 🎮',
  'كتب 📚',
  'موسيقى 🎵',
];

class ExploreScreen extends ConsumerStatefulWidget {
  const ExploreScreen({super.key});

  @override
  ConsumerState<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends ConsumerState<ExploreScreen> {
  int _category = 0;

  Future<void> _toggle(String id, bool follow) async {
    try {
      await ref.read(socialRepositoryProvider).setFollow(id, follow);
    } catch (_) {}
    ref.invalidate(followingIdsProvider);
    ref.invalidate(storiesProvider);
    ref.invalidate(feedProvider);
  }

  @override
  Widget build(BuildContext context) {
    final trending =
        ref.watch(trendingProvider).valueOrNull ?? const <TrendingTopic>[];
    final following =
        ref.watch(followingIdsProvider).valueOrNull ?? const <String>{};
    final people =
        ref.watch(suggestedUsersProvider).valueOrNull ?? const <AppUser>[];

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          const SliverAppBar(floating: true, title: Text('استكشف')),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => showSoon(context, 'البحث'),
                decoration: const InputDecoration(
                  hintText: 'ابحث عن أشخاص أو اهتمامات',
                  prefixIcon: AppIcon(Icons.search_rounded),
                ),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: SizedBox(
              height: 60,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                itemCount: _categories.length,
                separatorBuilder: (context, i) => const SizedBox(width: 8),
                itemBuilder: (context, i) => ChoiceChip(
                  label: Text(_categories[i]),
                  selected: i == _category,
                  showCheckmark: false,
                  shape: const StadiumBorder(),
                  onSelected: (_) => setState(() => _category = i),
                ),
              ),
            ),
          ),
          const SliverToBoxAdapter(child: _SectionTitle('الأكثر تداولاً')),
          SliverList.builder(
            itemCount: trending.length,
            itemBuilder: (context, i) => ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 20),
              leading: SizedBox(
                width: 28,
                child: Text(
                  toArabicDigits(i + 1),
                  style: context.textStyles.titleMedium?.copyWith(
                    color: context.muted,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              title: Text(
                trending[i].tag,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              subtitle: Text('${compactCount(trending[i].posts)} منشور'),
              trailing: AppIcon(Icons.trending_up_rounded, color: context.muted),
              onTap: () => showSoon(context, 'صفحة الوسم'),
            ),
          ),
          const SliverToBoxAdapter(child: _SectionTitle('أشخاص قد تعرفهم')),
          SliverList.builder(
            itemCount: people.length,
            itemBuilder: (context, i) {
              final user = people[i];
              final followed = following.contains(user.id);
              return ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                leading: UserAvatar(user: user, openProfile: true),
                onTap: () => openUserProfile(context, user),
                title: Text(
                  user.name,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: !kShowHandle ? null : Text('@${user.handle}',
                    textDirection: TextDirection.ltr),
                trailing: followed
                    ? OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(92, 38),
                        ),
                        onPressed: () =>
                            _toggle(user.id, false),
                        child: const Text('تتابعه'),
                      )
                    : FilledButton(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(92, 38),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: () =>
                            _toggle(user.id, true),
                        child: const Text('تابِع'),
                      ),
              );
            },
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
      child: Text(
        title,
        style: context.textStyles.titleMedium
            ?.copyWith(fontWeight: FontWeight.w900),
      ),
    );
  }
}
