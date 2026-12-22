class GradeSummary {
  static const letters = [
    'A+',
    'A',
    'A-',
    'B+',
    'B',
    'B-',
    'C+',
    'C',
    'C-',
    'D',
    'F',
  ];
  final counts = <String, int>{};
  final students = <String>{};
  int skipped = 0;
  int total = 0;
  double _sum = 0;
  double? get mean => total == 0 ? null : _sum / total;
  double? get passRate =>
      total == 0 ? null : 100 * (total - (counts['F'] ?? 0)) / total;

  GradeSummary(Iterable<Map<String, dynamic>> rows) {
    for (final row in rows) {
      final id = row['student_id'];
      final score = row['total_score'];
      final letter = row['letter_grade'];
      final code = row['course_code'];
      if (id is! String ||
          id.trim().isEmpty ||
          code is! String ||
          code.trim().isEmpty ||
          score is! num ||
          !score.isFinite ||
          score < 0 ||
          score > 100 ||
          letter is! String ||
          !letters.contains(letter)) {
        skipped++;
        continue;
      }
      students.add(id.trim().toLowerCase());
      counts[letter] = (counts[letter] ?? 0) + 1;
      total++;
      _sum += score;
    }
  }
}
