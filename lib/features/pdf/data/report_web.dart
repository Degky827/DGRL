import 'dart:js_interop';
import 'dart:typed_data';
import '../../student/presentation/providers/student_portal_provider.dart';

@JS('showTranscript')
external void _show(JSObject report, JSUint8Array bytes, JSBoolean print);

bool showBrowserReport(StudentPortalState p, Uint8List bytes, bool print) {
  final student = p.currentStudent!;
  final report = {
    'student': [
      student.fullName,
      student.studentId,
      student.department,
    ].join(' · '),
    'cgpa': p.cgpa?.toStringAsFixed(2) ?? 'N/A',
    'terms': [
      for (final term in p.semesters)
        {
          'name': term,
          'gpa':
              p.gpaFor(p.getGradesForSemester(term))?.toStringAsFixed(2) ??
              'N/A',
          'rows': [
            for (final g in p.getGradesForSemester(term))
              [
                g.courseCode,
                p.getCourseInfo(g.courseCode)?.courseTitle ?? '',
                p.getCourseInfo(g.courseCode)?.creditHours ?? 'N/A',
                g.midScore,
                g.assignmentScore,
                g.finalScore,
                g.totalScore,
                g.letterGrade,
              ],
          ],
        },
    ],
  };
  _show(report.jsify() as JSObject, bytes.toJS, print.toJS);
  return true;
}
