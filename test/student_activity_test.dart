import 'package:flutter_test/flutter_test.dart';
import 'package:grade/features/student/data/student_activity.dart';

void main() {
  final today = DateTime(2026, 12, 20);
  test('upcoming events use date rather than creation order', () {
    final events = [
      {'date': '2027-01-01', 'type': 'Exam'},
      {'date': '2026-12-20', 'type': 'Exam'},
      {'date': '2026-12-22', 'type': 'Holiday'},
      {'date': '2026-12-19', 'type': 'Exam'},
      {'date': '2027-02-31', 'type': 'Exam'},
    ];
    expect(upcomingEvents(events, today, 'Exam').map((e) => e['date']), [
      '2026-12-20',
      '2027-01-01',
    ]);
    expect(upcomingEvents(events, today, '').length, 3);
  });
  test('course statistics handle late, future and invalid attendance', () {
    final records = [
      for (final entry in {
        17: 'Absent',
        18: 'Late',
        19: 'Present',
        20: 'present',
        21: 'Present',
        16: 'Unknown',
      }.entries)
        {
          'course_code': 'CS1',
          'date': '2026-12-${entry.key}',
          'status': entry.value,
        },
      {'course_code': 'CS2', 'date': '2026-12-20', 'status': 'Absent'},
    ];
    final summary = AttendanceSummary(records, today, course: 'CS1');
    expect(summary.counts, {'Present': 2, 'Late': 1, 'Absent': 1});
    expect(summary.streak, 2);
    expect(summary.excluded, 2);
    expect(summary.rate, '50%');
    expect(AttendanceSummary(records, today, course: 'CS3').rate, '—');
  });
  test('clearance status counts preserve pending decisions', () {
    expect(
      clearanceCounts([
        for (final s in ['approved', 'declined', 'pending', 'pending'])
          {'status': s},
      ]),
      {'pending': 2, 'approved': 1, 'declined': 1},
    );
  });
}
