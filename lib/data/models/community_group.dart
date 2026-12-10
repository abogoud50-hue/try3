/// خصوصية المجموعة داخل المجتمع.
enum GroupPrivacy {
  /// يراها كل أعضاء المجتمع وينضمون مباشرة.
  public('public', 'عامة', 'ينضم إليها أعضاء المجتمع مباشرة'),

  /// يراها الجميع، والانضمام بطلب يوافق عليه مالك المجموعة.
  private('private', 'خاصة', 'الانضمام بطلب يوافق عليه المالك');

  const GroupPrivacy(this.db, this.label, this.hint);
  final String db;
  final String label;
  final String hint;

  static GroupPrivacy fromDb(Object? v) => GroupPrivacy.values
      .firstWhere((p) => p.db == v, orElse: () => GroupPrivacy.public);
}

/// علاقة المستخدم بالمجموعة.
enum GroupStatus {
  none,
  pending,
  member;

  static GroupStatus fromDb(Object? v) => GroupStatus.values
      .firstWhere((s) => s.name == v, orElse: () => GroupStatus.none);
}

class CommunityGroup {
  const CommunityGroup({
    required this.id,
    required this.communityId,
    required this.name,
    this.description = '',
    this.privacy = GroupPrivacy.public,
    this.members = 0,
    this.status = GroupStatus.none,
    this.isOwner = false,
    this.pendingRequests = 0,
  });

  final String id;
  final String communityId;
  final String name;
  final String description;
  final GroupPrivacy privacy;
  final int members;
  final GroupStatus status;
  final bool isOwner;

  /// عدد طلبات الانضمام المعلّقة (يراه المالك فقط).
  final int pendingRequests;

  CommunityGroup copyWith({
    String? name,
    String? description,
    GroupPrivacy? privacy,
    int? members,
    GroupStatus? status,
    int? pendingRequests,
  }) =>
      CommunityGroup(
        id: id,
        communityId: communityId,
        name: name ?? this.name,
        description: description ?? this.description,
        privacy: privacy ?? this.privacy,
        members: members ?? this.members,
        status: status ?? this.status,
        isOwner: isOwner,
        pendingRequests: pendingRequests ?? this.pendingRequests,
      );
}
