import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grade/features/student/data/grade_summary.dart';
import 'package:grade/features/admin/presentation/screens/academic_reports.dart';

void main() {
  const row = {
    'student_id': 'bdu1',
    'course_code': 'CS1',
    'letter_grade': 'A',
    'total_score': 87,
  };
  test('counts results separately from students', () {
    final s = GradeSummary([
      row,
      {...row, 'course_code': 'CS2', 'total_score': 29, 'letter_grade': 'F'},
    ]);
    expect(s.students.length, 1);
    expect(s.total, 2);
    expect(s.mean, 58);
    expect(s.passRate, 50);
    expect(s.counts, {'A': 1, 'F': 1});
  });
  test('invalid rows do not alter the denominator', () {
    final s = GradeSummary([
      {...row, 'total_score': double.nan},
      {...row, 'letter_grade': 'X'},
      {...row, 'student_id': ''},
      {...row, 'total_score': 101},
    ]);
    expect(s.skipped, 4);
    expect(s.mean, isNull);
    expect(s.passRate, isNull);
  });
  testWidgets('reports fit narrow screens', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 280,
            child: GradeBreakdown(summary: GradeSummary([row])),
          ),
        ),
      ),
    );
    expect(find.text('100.0%'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('no semesters shows empty state', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: AcademicReports(semesters: [])),
    );
    expect(find.textContaining('Add a course'), findsOneWidget);
  });
}
