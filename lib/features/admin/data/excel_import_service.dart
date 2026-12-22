import '../../student/data/academic_store.dart';
import 'package:file_picker/file_picker.dart';
import 'package:excel/excel.dart' as excel_lib;
import '../../../core/utils/validation.dart';
import '../../student/data/firestore_service.dart';

import '../../student/domain/models/student.dart';
import '../../student/domain/models/course.dart';
import '../../student/domain/models/grade.dart';

// ─── Staging row models (editable before submit) ───────────────

class StagedStudentRow {
  String studentId;
  String fullName;
  String department;
  String batch;
  String phone;
  String ageStr;
  String sex;

  StagedStudentRow({
    required this.studentId,
    required this.fullName,
    required this.department,
    this.batch = '',
    this.phone = '',
    this.ageStr = '',
    this.sex = '',
  });

  String get email => '$studentId@bdu.edu.et';

  int? get age => int.tryParse(ageStr);
}

class StagedCourseRow {
  String courseCode;
  String courseTitle;
  String creditHoursStr;
  String instructor;
  String semester;
  String department;

  StagedCourseRow({
    required this.courseCode,
    required this.courseTitle,
    required this.creditHoursStr,
    required this.instructor,
    required this.semester,
    this.department = '',
  });

  int get creditHours => int.parse(creditHoursStr);
}

class StagedGradeRow {
  String studentId;
  String courseCode;
  String midStr;
  String assignmentStr;
  String finalStr;
  String semester;

  StagedGradeRow({
    required this.studentId,
    required this.courseCode,
    this.midStr = '0',
    this.assignmentStr = '0',
    this.finalStr = '0',
    required this.semester,
  });

  double get midScore => double.parse(midStr);
  double get assignmentScore => double.parse(assignmentStr);
  double get finalScore => double.parse(finalStr);
}

// ─── Validation error returned during parse ────────────────────

class StagingError {
  final int row;
  final String message;

  StagingError(this.row, this.message);
}

// ─── Parse result with data + errors ──────────────────────────

class ParseResult<T> {
  final List<T> rows;
  final List<StagingError> errors;
  final int totalRows;

  ParseResult({
    required this.rows,
    required this.errors,
    required this.totalRows,
  });

  bool get hasErrors => errors.isNotEmpty;
}

// ─── Submit result ─────────────────────────────────────────────

class SubmitResult {
  final int successCount;
  final int errorCount;
  final List<String> errors;

  SubmitResult({
    required this.successCount,
    required this.errorCount,
    required this.errors,
  });

  bool get hasErrors => errors.isNotEmpty;
}

// ─── Service ───────────────────────────────────────────────────

class ExcelImportService {
  Future<PlatformFile?> pickExcelFile() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['xlsx'],
      withData: true,
      allowMultiple: false,
    );
    if (result == null || result.files.isEmpty) return null;
    return result.files.first;
  }

  // ─── PARSE (load into staging, no DB writes) ─────────────────

  ParseResult<StagedStudentRow> parseStudents(List<int> bytes) {
    final rows = <StagedStudentRow>[];
    final errors = <StagingError>[];
    int totalRows = 0;
    final seen = <String>{};

    try {
      final excel = excel_lib.Excel.decodeBytes(bytes);

      for (final table in excel.tables.keys) {
        final sheet = excel.tables[table];
        if (sheet == null || sheet.rows.isEmpty) continue;
        final data = sheet.rows;
        final header = data.first;
        final expected = ['studentid|id', 'fullname|name'];
        if (!expected.asMap().entries.every(
          (entry) => entry.value
              .split('|')
              .contains(
                _cellStr(
                  header,
                  entry.key,
                ).toLowerCase().replaceAll(RegExp('[^a-z0-9]'), ''),
              ),
        )) {
          errors.add(
            StagingError(
              1,
              '$table: unexpected column order. Expected ${expected.map((x) => x.split("|").first).join(", ")}',
            ),
          );
          continue;
        }

        for (int i = 1; i < data.length; i++) {
          totalRows++;
          final row = data[i];
          if (row.isEmpty ||
              row.every(
                (c) =>
                    c == null ||
                    c.value == null ||
                    c.value.toString().trim().isEmpty,
              )) {
            continue;
          }

          String rawId = _cellStr(row, 0);
          final fullName = _cellStr(row, 1);
          final department = _cellStr(row, 2);
          final batch = _cellStr(row, 3);
          final phone = _cellStr(row, 4);
          final ageStr = _cellStr(row, 5);
          final sex = _cellStr(row, 6);

          if (!validStudent(studentKey(rawId), fullName, ageStr)) {
            errors.add(StagingError(i + 1, 'Invalid student ID, name or age'));
            continue;
          }

          rawId = studentKey(rawId);
          if (!seen.add(rawId)) {
            errors.add(StagingError(i + 1, 'Duplicate student in $table'));
            continue;
          }
          rows.add(
            StagedStudentRow(
              studentId: rawId,
              fullName: fullName,
              department: department,
              batch: batch,
              phone: phone,
              ageStr: ageStr,
              sex: sex,
            ),
          );
        }
      }
    } catch (e) {
      rows.clear();
      errors.add(StagingError(0, 'File parse error: $e'));
    }

    return ParseResult(rows: rows, errors: errors, totalRows: totalRows);
  }

  ParseResult<StagedCourseRow> parseCourses(List<int> bytes) {
    final rows = <StagedCourseRow>[];
    final errors = <StagingError>[];
    int totalRows = 0;
    final seen = <String>{};

    try {
      final excel = excel_lib.Excel.decodeBytes(bytes);

      for (final table in excel.tables.keys) {
        final sheet = excel.tables[table];
        if (sheet == null || sheet.rows.isEmpty) continue;
        final data = sheet.rows;
        final header = data.first;
        final expected = [
          'coursecode|code',
          'coursetitle|title|coursename',
          'credithours|credits',
          'instructor',
          'semester',
        ];
        if (!expected.asMap().entries.every(
          (entry) => entry.value
              .split('|')
              .contains(
                _cellStr(
                  header,
                  entry.key,
                ).toLowerCase().replaceAll(RegExp('[^a-z0-9]'), ''),
              ),
        )) {
          errors.add(
            StagingError(
              1,
              '$table: unexpected column order. Expected ${expected.map((x) => x.split("|").first).join(", ")}',
            ),
          );
          continue;
        }

        for (int i = 1; i < data.length; i++) {
          totalRows++;
          final row = data[i];
          if (row.isEmpty ||
              row.every(
                (c) =>
                    c == null ||
                    c.value == null ||
                    c.value.toString().trim().isEmpty,
              )) {
            continue;
          }

          final courseCode = _cellStr(row, 0);
          final courseTitle = _cellStr(row, 1);
          final creditHoursStr = _cellStr(row, 2);
          final instructor = _cellStr(row, 3);
          final semester = _cellStr(row, 4);
          final department = _cellStr(row, 5);

          if (!validCredits(creditHoursStr) ||
              courseCode.isEmpty ||
              courseTitle.isEmpty ||
              instructor.isEmpty ||
              semester.isEmpty) {
            errors.add(
              StagingError(
                i + 1,
                'Code, title, instructor, semester and positive integer credits required',
              ),
            );
            continue;
          }

          if (!seen.add(courseCode.toUpperCase())) {
            errors.add(StagingError(i + 1, 'Duplicate course in $table'));
            continue;
          }
          rows.add(
            StagedCourseRow(
              courseCode: courseCode,
              courseTitle: courseTitle,
              creditHoursStr: creditHoursStr,
              instructor: instructor,
              semester: semester,
              department: department,
            ),
          );
        }
      }
    } catch (e) {
      rows.clear();
      errors.add(StagingError(0, 'File parse error: $e'));
    }

    return ParseResult(rows: rows, errors: errors, totalRows: totalRows);
  }

  ParseResult<StagedGradeRow> parseGrades(List<int> bytes) {
    final rows = <StagedGradeRow>[];
    final errors = <StagingError>[];
    int totalRows = 0;
    final seen = <String>{};

    try {
      final excel = excel_lib.Excel.decodeBytes(bytes);

      for (final table in excel.tables.keys) {
        final sheet = excel.tables[table];
        if (sheet == null || sheet.rows.isEmpty) continue;
        final data = sheet.rows;
        final header = data.first;
        final expected = [
          'studentid|id',
          'coursecode|code',
          'mid|midscore|midterm',
          'assignment|assignmentscore',
          'final|finalscore|finalexam',
          'semester',
        ];
        if (!expected.asMap().entries.every(
          (entry) => entry.value
              .split('|')
              .contains(
                _cellStr(
                  header,
                  entry.key,
                ).toLowerCase().replaceAll(RegExp('[^a-z0-9]'), ''),
              ),
        )) {
          errors.add(
            StagingError(
              1,
              '$table: unexpected column order. Expected ${expected.map((x) => x.split("|").first).join(", ")}',
            ),
          );
          continue;
        }

        for (int i = 1; i < data.length; i++) {
          totalRows++;
          final row = data[i];
          if (row.isEmpty ||
              row.every(
                (c) =>
                    c == null ||
                    c.value == null ||
                    c.value.toString().trim().isEmpty,
              )) {
            continue;
          }

          final studentId = studentKey(_cellStr(row, 0));
          final courseCode = _cellStr(row, 1);
          final midStr = _cellStr(row, 2);
          final assignmentStr = _cellStr(row, 3);
          final finalStr = _cellStr(row, 4);
          final semester = _cellStr(row, 5);

          if (!validStudent(studentId, "grade", "") ||
              !validMarks(midStr, assignmentStr, finalStr) ||
              courseCode.isEmpty ||
              semester.isEmpty) {
            errors.add(
              StagingError(
                i + 1,
                'Check student ID, course, semester and three nonnegative marks totaling at most 100',
              ),
            );
            continue;
          }

          if (!seen.add(
            [
              studentId,
              courseCode.toUpperCase(),
              semester.toLowerCase(),
            ].join('\u0000'),
          )) {
            errors.add(StagingError(i + 1, 'Duplicate grade in $table'));
            continue;
          }
          rows.add(
            StagedGradeRow(
              studentId: studentId,
              courseCode: courseCode,
              midStr: midStr,
              assignmentStr: assignmentStr,
              finalStr: finalStr,
              semester: semester,
            ),
          );
        }
      }
    } catch (e) {
      rows.clear();
      errors.add(StagingError(0, 'File parse error: $e'));
    }

    return ParseResult(rows: rows, errors: errors, totalRows: totalRows);
  }

  // ─── SUBMIT (validate + write to DB, called from preview) ────

  Future<SubmitResult> submitStudents(List<StagedStudentRow> staged) async {
    final errors = <String>[];
    int successCount = 0;

    await _bounded(staged.length, (i) async {
      final s = staged[i];
      try {
        s.studentId = studentKey(s.studentId);
        if (!validStudent(s.studentId, s.fullName, s.ageStr)) {
          throw FormatException('Invalid ID, name or age');
        }
        final student = Student(
          studentId: s.studentId,
          fullName: s.fullName,
          department: s.department,
          batch: s.batch,
          email: s.email,

          phone: s.phone.isNotEmpty ? s.phone : null,
          age: s.age,
          sex: s.sex.isNotEmpty ? s.sex : null,
        );

        await FirestoreService().addStudent(student);
        successCount++;
      } catch (e) {
        errors.add('Row ${i + 1} (${s.studentId}): ${e.toString()}');
      }
    });

    return SubmitResult(
      successCount: successCount,
      errorCount: errors.length,
      errors: errors,
    );
  }

  Future<SubmitResult> submitCourses(List<StagedCourseRow> staged) async {
    final errors = <String>[];
    int successCount = 0;

    await _bounded(staged.length, (i) async {
      final s = staged[i];
      try {
        final course = Course(
          courseCode: s.courseCode,
          courseTitle: s.courseTitle,
          creditHours: s.creditHours,
          instructor: s.instructor,
          semester: s.semester,
          department: s.department,
          schedule: CourseSchedule(
            dayOfWeek: 'Monday',
            startTime: '09:00',
            endTime: '10:30',
          ),
        );

        await AcademicStore.addCourse(course);
        successCount++;
      } catch (e) {
        errors.add('Row ${i + 1} (${s.courseCode}): ${e.toString()}');
      }
    });

    return SubmitResult(
      successCount: successCount,
      errorCount: errors.length,
      errors: errors,
    );
  }

  Future<SubmitResult> submitGrades(List<StagedGradeRow> staged) async {
    final errors = <String>[];
    int successCount = 0;

    // Pre-load for cross-checks
    await _bounded(staged.length, (i) async {
      final s = staged[i];
      try {
        s.studentId = studentKey(s.studentId);
        if (!validMarks(s.midStr, s.assignmentStr, s.finalStr)) {
          throw FormatException('Invalid marks');
        }
        final grade = Grade.create(
          studentId: s.studentId,
          courseCode: s.courseCode,
          midScore: s.midScore,
          assignmentScore: s.assignmentScore,
          finalScore: s.finalScore,
          semester: s.semester,
        );

        await AcademicStore.addGrade(grade);
        successCount++;
      } catch (e) {
        errors.add('Row ${i + 1}: ${e.toString()}');
      }
    });

    return SubmitResult(
      successCount: successCount,
      errorCount: errors.length,
      errors: errors,
    );
  }

  // Limit concurrent writes so large workbooks do not flood Firebase.
  Future<void> _bounded(int length, Future<void> Function(int) submit) async {
    int next = 0;
    Future<void> worker() async {
      while (next < length) {
        await submit(next++);
      }
    }

    await Future.wait(List.generate(4, (_) => worker()));
  }
  // ─── HELPERS ──────────────────────────────────────────────────

  String _cellStr(List<excel_lib.Data?> row, int index) {
    if (index >= row.length) return '';
    final cell = row[index];
    if (cell == null) return '';
    final val = cell.value;
    if (val == null) return '';
    return val.toString().trim();
  }
}
