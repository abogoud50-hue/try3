/// كلمة مفتاحية (وسم # أو كلمة شائعة) مع عدد المنشورات التي تحتويها.
class KeywordHit {
  const KeywordHit({required this.keyword, required this.count});

  final String keyword;
  final int count;

  bool get isTag => keyword.startsWith('#');
}
