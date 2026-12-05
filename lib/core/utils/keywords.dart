import '../../data/models/keyword_hit.dart';

final _tokenRe = RegExp(r'#?[\p{L}\p{N}_]+', unicode: true);

/// يستخرج الكلمات المفتاحية (الوسوم أولاً ثم الكلمات) التي تحتوي [query]
/// من قائمة نصوص، مع عدّ المنشورات (مرة واحدة لكل نص).
List<KeywordHit> extractKeywords(
  Iterable<String> texts,
  String query, {
  int limit = 20,
}) {
  final q = query.replaceAll('#', '').trim().toLowerCase();
  if (q.isEmpty) return const [];

  final counts = <String, int>{};
  final shown = <String, String>{};

  for (final text in texts) {
    final seen = <String>{};
    for (final m in _tokenRe.allMatches(text)) {
      final token = m.group(0)!;
      final bare = token.replaceAll('#', '');
      if (bare.length < 2) continue;
      if (!bare.toLowerCase().contains(q)) continue;
      final key = token.toLowerCase();
      if (!seen.add(key)) continue;
      counts[key] = (counts[key] ?? 0) + 1;
      shown.putIfAbsent(key, () => token);
    }
  }

  final hits = [
    for (final e in counts.entries)
      KeywordHit(keyword: shown[e.key]!, count: e.value),
  ]..sort((a, b) {
      if (a.isTag != b.isTag) return a.isTag ? -1 : 1;
      final c = b.count.compareTo(a.count);
      return c != 0 ? c : a.keyword.compareTo(b.keyword);
    });

  return hits.take(limit).toList();
}
