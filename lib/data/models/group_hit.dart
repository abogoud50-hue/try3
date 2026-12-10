import 'community.dart';
import 'community_group.dart';

/// نتيجة بحث عن مجموعة، مع المجتمع الذي تنتمي إليه (لفتحه عند الضغط).
class GroupHit {
  const GroupHit({required this.group, required this.community});

  final CommunityGroup group;
  final Community community;
}
