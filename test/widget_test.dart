import 'package:flutter_test/flutter_test.dart';
import 'package:grade/core/utils/validation.dart';
import 'package:grade/features/student/data/gpa.dart';
import 'package:grade/features/auth/data/auth_repository.dart';
import 'package:grade/features/admin/data/excel_import_service.dart';
import 'package:grade/features/student/domain/models/course.dart';
import 'package:grade/features/student/domain/models/student.dart';
import 'package:grade/features/student/domain/models/grade.dart';
import 'package:excel/excel.dart';
import 'package:grade/main.dart' show DGRLApp;

Course course(String code, int hours) => Course(
  courseCode: code,
  courseTitle: 'Test',
  creditHours: hours,
  instructor: 'T',
  semester: '1',
  schedule: CourseSchedule(
    dayOfWeek: 'Monday',
    startTime: '09:00',
    endTime: '10:00',
  ),
);
Grade grade(String code, double marks) => Grade.create(
  studentId: 'bdu1',
  courseCode: code,
  semester: '1',
  midScore: 0,
  assignmentScore: 0,
  finalScore: marks,
);
void main() {
  test('repeated course code across semesters is rejected', () {
    final book = Excel.createExcel();
    final sheet = book['Sheet1'];
    for (final r in [
      ['Course Code', 'Course Title', 'Credit Hours', 'Instructor', 'Semester'],
      ['CS1', 'Basics', '3', 'T', '1'],
      ['cs1', 'Basics', '3', 'T', '2'],
      ['CS2', 'Lab', '0', 'T', '1'],
    ]) {
      sheet.appendRow(r.map(TextCellValue.new).toList());
    }
    final parsed = ExcelImportService().parseCourses(book.encode()!);
    expect(parsed.rows.single.courseCode, 'CS1');
    expect(parsed.errors.length, 2);
    expect(ExcelImportService().parseStudents(book.encode()!).rows, isEmpty);
  });

  test('application entry point compiles', () {
    expect(const DGRLApp(), isA<DGRLApp>());
  });
  test('student account normalization', () {
    expect(AuthRepository.emailFor(' BDU123 '), 'bdu123@bdu.edu.et');
    expect(studentKey('123'), 'bdu123');
    expect(studentKey(' '), '');
  });
  test('student documents discard old passwords', () {
    expect(
      Student.fromMap({'password': 'old'}).toMap().containsKey('password'),
      isFalse,
    );
  });
  test('reject missing ID and negative age', () {
    expect(validStudent('bdu', 'A', ''), isFalse);
    expect(validStudent('bdu1', 'A', '-1'), isFalse);
  });
  test('credits must be positive integers', () {
    for (final s in ['0', '-1', '1.5', '']) {
      expect(validCredits(s), isFalse);
    }
  });
  test('reject invalid marks', () {
    for (final s in ['NaN', 'Infinity', '-1', '', '51']) {
      expect(validMarks('25', '25', s), isFalse);
    }
    expect(validMarks('25', '25', '50'), isTrue);
  });
  test('weighted calculation', () {
    expect(
      weightedGpa(
        [grade('A', 90), grade('B', 70)],
        [course('A', 1), course('B', 3)],
      ),
      3.25,
    );
  });
  test('missing, ambiguous or invalid credits suppress GPA', () {
    for (final rows in <List<Course>>[
      [],
      [course('A', 0)],
      [course('A', 1), course('a', 2)],
    ]) {
      expect(weightedGpa([grade('A', 90)], rows), isNull);
    }
  });
  test('workbook skips invalid marks and reports source row', () {
    final book = Excel.createExcel();
    final sheet = book['Sheet1'];
    for (final r in [
      ['student_id', 'course_code', 'mid', 'assignment', 'final', 'semester'],
      ['1', 'A', '20', '20', '60', '1'],
      ['2', 'A', '20', '20', '61', '1'],
      ['bdu1', 'a', '20', '20', '60', '1'],
    ]) {
      sheet.appendRow(r.map(TextCellValue.new).toList());
    }
    final parsed = ExcelImportService().parseGrades(book.encode()!);
    expect(parsed.rows.single.studentId, 'bdu1');
    expect(parsed.errors.first.row, 3);
    expect(parsed.errors.last.message, contains("Duplicate"));
  });
}
