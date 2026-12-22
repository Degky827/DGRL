import 'dart:typed_data';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import '../../student/presentation/providers/student_portal_provider.dart';

Future<Uint8List> transcript(StudentPortalState p) async {
  final doc = pw.Document();
  final s = p.currentStudent;
  final date = DateFormat.yMMMMd('en_US').format(DateTime.now());
  final navy = PdfColor.fromHex('#0B50BF');
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(32),
      footer: (c) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Text(
          'DGRL    |    $date    |    ${c.pageNumber} / ${c.pagesCount}',
          style: const pw.TextStyle(fontSize: 9),
        ),
      ),
      build: (_) => [
        pw.Container(
          width: double.infinity,
          color: navy,
          padding: const pw.EdgeInsets.all(18),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                'Digital Grade-Report Locker',
                style: pw.TextStyle(
                  fontSize: 22,
                  color: PdfColors.white,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.Text(
                'Official Academic Transcript',
                style: const pw.TextStyle(color: PdfColors.white),
              ),
            ],
          ),
        ),
        pw.SizedBox(height: 16),
        pw.Text(
          '${s?.fullName ?? ""}   |   ${s?.studentId ?? ""}   |   ${s?.department ?? ""}',
        ),
        pw.SizedBox(height: 10),
        pw.Text(
          'CGPA: ${p.cgpa?.toStringAsFixed(2) ?? "N/A"}     Semesters: ${p.semesters.length}     Courses: ${p.grades.length}     Credits: ${p.grades.fold<int>(0, (a, g) => a + (p.getCourseInfo(g.courseCode)?.creditHours ?? 0))}',
        ),
        for (final term in p.semesters) ...[
          pw.SizedBox(height: 22),
          pw.Text(
            '$term     GPA: ${p.gpaFor(p.getGradesForSemester(term))?.toStringAsFixed(2) ?? "N/A"}',
            style: pw.TextStyle(color: navy, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 8),
          pw.TableHelper.fromTextArray(
            headers: [
              'Code',
              'Course',
              'Cr',
              'Mid',
              'Assign.',
              'Final',
              'Total',
              'Grade',
            ],
            headerDecoration: pw.BoxDecoration(color: navy),
            headerStyle: pw.TextStyle(
              fontSize: 9,
              color: PdfColors.white,
              fontWeight: pw.FontWeight.bold,
            ),
            cellStyle: const pw.TextStyle(fontSize: 9),
            border: null,
            oddRowDecoration: const pw.BoxDecoration(color: PdfColors.grey100),
            data: [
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
          ),
        ],
      ],
    ),
  );
  return doc.save();
}
