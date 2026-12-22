import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../domain/models/course.dart';
import '../domain/models/grade.dart';
import '../../../core/utils/validation.dart';

class AcademicStore {
  static FirebaseFirestore get db => FirebaseFirestore.instance;

  static Future<void> _insert(
    String collection,
    List<String> key,
    Map<String, dynamic> values,
    Query legacy,
  ) async {
    final ref = db
        .collection(collection)
        .doc(base64Url.encode(utf8.encode(jsonEncode(key))));
    if ((await legacy.limit(1).get()).docs.isNotEmpty) {
      throw StateError('Duplicate record in $collection');
    }
    await db.runTransaction((tx) async {
      if ((await tx.get(ref)).exists) {
        throw StateError('Duplicate record in $collection');
      }
      tx.set(ref, values);
    });
  }

  static Future<void> addCourse(Course course) async {
    final code = course.courseCode.trim().toUpperCase();
    if (course.creditHours <= 0 ||
        [
          code,
          course.courseTitle,
          course.instructor,
          course.semester,
        ].any((x) => x.trim().isEmpty)) {
      throw FormatException('Invalid course');
    }
    final legacy = db
        .collection('courses')
        .where(
          'course_code',
          whereIn: {
            code,
            code.toLowerCase(),
            course.courseCode.trim(),
          }.toList(),
        );
    await _insert(
      'courses',
      [code],
      {...course.toMap(), 'course_code': code},
      legacy,
    );
  }

  static Future<void> addGrade(Grade grade) async {
    final id = studentKey(grade.studentId),
        code = grade.courseCode.trim().toUpperCase(),
        term = grade.semester.trim();
    if (!validStudent(id, 'grade', '') ||
        code.isEmpty ||
        term.isEmpty ||
        !validMarks(
          '${grade.midScore}',
          '${grade.assignmentScore}',
          '${grade.finalScore}',
        )) {
      throw FormatException('Invalid grade');
    }
    final matches = await Future.wait([
      db
          .collection('students')
          .where('student_id', isEqualTo: id)
          .limit(1)
          .get(),
      db
          .collection('courses')
          .where(
            'course_code',
            whereIn: {
              code,
              code.toLowerCase(),
              grade.courseCode.trim(),
            }.toList(),
          )
          .limit(2)
          .get(),
    ]);
    if (matches.first.docs.isEmpty) throw StateError('Unknown student $id');
    if (matches.last.docs.length != 1) {
      throw StateError('Missing or ambiguous course $code');
    }
    final stored = matches.last.docs.single.get('course_code') as String;
    final legacy = db
        .collection('grades')
        .where('student_id', isEqualTo: id)
        .where('course_code', isEqualTo: stored)
        .where('semester', isEqualTo: term);
    final record = Grade.create(
      studentId: id,
      courseCode: stored,
      semester: term,
      midScore: grade.midScore,
      assignmentScore: grade.assignmentScore,
      finalScore: grade.finalScore,
    );
    await _insert(
      'grades',
      [id, code, term.toLowerCase()],
      record.toMap(),
      legacy,
    );
  }
}
