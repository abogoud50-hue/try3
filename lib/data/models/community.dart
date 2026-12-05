/// مجتمع (يظهر في نتائج البحث).
class Community {
  const Community({
    required this.id,
    required this.name,
    this.description = '',
    this.members = 0,
  });

  final String id;
  final String name;
  final String description;
  final int members;
}
