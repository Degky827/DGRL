import '../domain/models/grade.dart';
import '../domain/models/course.dart';

double? weightedGpa(Iterable<Grade> grades, Iterable<Course> courses) {
  final credits = <String, int>{};
  for (final c in courses) {
    final code = c.courseCode.trim().toUpperCase();
    credits[code] = credits.containsKey(code) ? 0 : c.creditHours;
  }
  var total = 0;
  var points = 0.0;
  for (final g in grades) {
    final hours = credits[g.courseCode.trim().toUpperCase()];
    if (hours == null ||
        hours <= 0 ||
        !const {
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
        }.contains(g.letterGrade)) {
      return null;
    }
    points += hours * Grade.gradePoint(g.letterGrade);
    total += hours;
  }
  return total == 0 ? null : points / total;
}
