typedef ServiceRow = Map<String, dynamic>;

String dayKey(DateTime day) => day.toIso8601String().split('T').first;

bool validServiceDay(dynamic value) {
  if (value is! String) return false;
  final parsed = DateTime.tryParse(value);
  return parsed != null &&
      parsed.year >= 1900 &&
      parsed.year <= 2200 &&
      dayKey(parsed) == value;
}

List<ServiceRow> upcomingEvents(
  Iterable<ServiceRow> rows,
  DateTime today,
  String type,
) {
  final start = dayKey(today);
  return rows
      .where(
        (r) =>
            validServiceDay(r['date']) &&
            (type.isEmpty || r['type'] == type) &&
            r['date'].compareTo(start) >= 0,
      )
      .toList()
    ..sort((a, b) {
      final order = a['date'].toString().compareTo(b['date'].toString());
      return order != 0
          ? order
          : a['title'].toString().compareTo(b['title'].toString());
    });
}

class AttendanceSummary {
  static const statuses = ['Present', 'Absent', 'Late'];
  final counts = {for (final status in statuses) status: 0};
  final rows = <ServiceRow>[];
  int excluded = 0;
  int get streak => rows
      .takeWhile(
        (r) => r['status'].toString().trim().toLowerCase() == 'present',
      )
      .length;
  String get rate => rows.isEmpty
      ? '—'
      : '${(100 * counts["Present"]! / rows.length).round()}%';
  AttendanceSummary(
    Iterable<ServiceRow> entries,
    DateTime today, {
    String course = '',
  }) {
    final end = dayKey(today);
    for (final row in entries) {
      final code = row['course_code'];
      if (course.isNotEmpty && course != code) continue;
      final status = row['status'].toString().trim().toLowerCase();
      final label = statuses
          .where((s) => s.toLowerCase() == status)
          .firstOrNull;
      if (label == null ||
          code is! String ||
          code.trim().isEmpty ||
          !validServiceDay(row['date']) ||
          row['date'].compareTo(end) > 0) {
        excluded++;
        continue;
      }
      rows.add(row);
      counts[label] = counts[label]! + 1;
    }
    rows.sort((a, b) => b['date'].toString().compareTo(a['date'].toString()));
  }
}

Map<String, int> clearanceCounts(Iterable<ServiceRow> requests) {
  final counts = {'pending': 0, 'approved': 0, 'declined': 0};
  for (final r in requests) {
    final status = r['status'];
    if (status is String && counts.containsKey(status)) {
      counts[status] = counts[status]! + 1;
    }
  }
  return counts;
}
