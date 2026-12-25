import '../../../core/config/app_config.dart';
import '../../../core/utils/debug_log.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../domain/models/student.dart';

class FirestoreService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final CollectionReference _studentsCollection = FirebaseFirestore.instance
      .collection('students');
  final FirebaseFunctions _functions = FirebaseFunctions.instanceFor(
    region: AppConfig.functionsRegion,
  );

  Future<void> _call(String function, Map<String, dynamic> data) async {
    if (_auth.currentUser == null) {
      throw StateError('Please sign in again.');
    }
    final callable = _functions.httpsCallable(
      function,
      options: HttpsCallableOptions(timeout: const Duration(seconds: 45)),
    );
    await callable.call(data);
  }

  Future<void> register(String code, String semester, {String? request}) async {
    try {
      await _call('registerCourse', {
        'course_code': code,
        'semester': semester,
        'request': ?request,
      });
    } on FirebaseFunctionsException catch (e) {
      throw StateError(e.message ?? 'Registration failed.');
    }
  }

  Future<String> addStudent(Student student) async {
    try {
      await _call('createStudent', student.toMap());
    } on FirebaseFunctionsException catch (e) {
      throw StateError(
        e.code == 'already-exists'
            ? 'Student or email already exists'
            : (e.message ?? 'Student creation failed (${e.code})'),
      );
    }
    try {
      await _auth.sendPasswordResetEmail(email: student.email);
    } on FirebaseAuthException {
      throw StateError(
        'Account created. Use Forgot Password to request the setup email.',
      );
    }
    return student.studentId;
  }

  Future<List<Map<String, dynamic>>> listChatUsers() async {
    if (_auth.currentUser == null) {
      throw StateError('Please sign in again.');
    }
    try {
      final callable = _functions.httpsCallable(
        'listChatUsers',
        options: HttpsCallableOptions(timeout: const Duration(seconds: 30)),
      );
      final result = await callable.call();
      final raw = result.data?['users'];
      if (raw is! List) return [];
      return raw
          .whereType<Map>()
          .map((m) => Map<String, dynamic>.from(m))
          .toList();
    } on FirebaseFunctionsException catch (e) {
      throw StateError(e.message ?? 'Could not load available users.');
    }
  }

  Future<Map<String, String>> startConversation({
    required String title,
    required List<String> members,
    required String type,
  }) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw StateError('Please sign in again.');
    final uniqueMembers = {...members, uid}.toList();
    if (type == 'direct' && uniqueMembers.length == 2) {
      final existing = await FirebaseFirestore.instance
          .collection('conversations')
          .where('members', arrayContains: uid)
          .get();
      for (final doc in existing.docs) {
        final data = doc.data();
        final roomMembers = (data['members'] as List?)?.cast<String>() ?? [];
        if (roomMembers.length == 2 &&
            uniqueMembers.every((m) => roomMembers.contains(m))) {
          return {
            'docId': doc.id,
            'title': (data['title'] ?? title).toString(),
          };
        }
      }
    }
    final doc = await FirebaseFirestore.instance
        .collection('conversations')
        .add({
          'title': title,
          'members': uniqueMembers,
          'type': type,
          'created_by': uid,
          'created': FieldValue.serverTimestamp(),
        });
    return {'docId': doc.id, 'title': title};
  }

  Future<void> submitAccountRequest({
    required String fullName,
    required String studentId,
    required String email,
    String department = '',
    String batch = '',
    String phone = '',
    String message = '',
  }) async {
    await FirebaseFirestore.instance.collection('account_requests').add({
      'full_name': fullName.trim(),
      'student_id': studentId.trim().toLowerCase(),
      'email': email.trim(),
      'department': department.trim(),
      'batch': batch.trim(),
      'phone': phone.trim(),
      'message': message.trim(),
      'status': 'pending',
      'created': FieldValue.serverTimestamp(),
    });
  }

  Future<void> reviewAccountRequest({
    required DocumentReference<Map<String, dynamic>> docRef,
    required bool approve,
    String note = '',
  }) async {
    await docRef.update({
      if (note.trim().isNotEmpty) 'reviewNote': note.trim(),
      'status': approve ? 'approved' : 'declined',
      'reviewed': FieldValue.serverTimestamp(),
    });
  }

  // Get student by student ID
  Future<Student?> getStudentById(String studentId) async {
    try {
      final querySnapshot = await _studentsCollection
          .where('student_id', isEqualTo: studentId)
          .limit(1)
          .get();

      if (querySnapshot.docs.isNotEmpty) {
        final doc = querySnapshot.docs.first;
        return Student.fromMap(doc.data() as Map<String, dynamic>);
      }
      return null;
    } catch (e) {
      debugLog('Error getting student: $e');
      return null;
    }
  }

  // Get students in bounded batches (paginated)
  Future<({List<Student> students, DocumentSnapshot? lastDoc})>
  getStudentsPage({int limit = 50, DocumentSnapshot? startAfter}) async {
    try {
      Query q = _studentsCollection.orderBy('student_id').limit(limit);
      if (startAfter != null) {
        q = q.startAfterDocument(startAfter);
      }
      final snap = await q.get();
      final students = snap.docs
          .map((doc) => Student.fromMap(doc.data() as Map<String, dynamic>))
          .toList();
      return (
        students: students,
        lastDoc: snap.docs.isEmpty ? null : snap.docs.last,
      );
    } catch (e) {
      debugLog('Error getting students page: $e');
      return (students: <Student>[], lastDoc: null);
    }
  }

  // Get all students (bounded to avoid unbounded collection reads)
  Future<List<Student>> getAllStudents({int limit = 500}) async {
    try {
      final querySnapshot = await _studentsCollection.limit(limit).get();
      return querySnapshot.docs
          .map((doc) => Student.fromMap(doc.data() as Map<String, dynamic>))
          .toList();
    } catch (e) {
      debugLog('Error getting all students: $e');
      return [];
    }
  }

  // Update student data by studentId (which is now the document ID)
  Future<bool> updateStudent(
    String studentId,
    Map<String, dynamic> data,
  ) async {
    try {
      await _studentsCollection.doc(studentId).update(data);
      return true;
    } catch (e) {
      debugLog('Error updating student: $e');
      return false;
    }
  }

  // Update student data using Student object
  Future<bool> updateStudentData(Student student) async {
    try {
      await _studentsCollection.doc(student.studentId).update(student.toMap());
      return true;
    } catch (e) {
      debugLog('Error updating student data: $e');
      return false;
    }
  }

  // Delete student
  Future<bool> deleteStudent(String studentId) async {
    try {
      await _studentsCollection.doc(studentId).delete();
      return true;
    } catch (e) {
      debugLog('Error deleting student: $e');
      return false;
    }
  }

  // Search students by name or department
  Future<List<Student>> searchStudents(String query) async {
    try {
      final querySnapshot = await _studentsCollection
          .where('full_name', isGreaterThanOrEqualTo: query)
          .where('full_name', isLessThanOrEqualTo: '$query\uf8ff')
          .get();

      return querySnapshot.docs
          .map((doc) => Student.fromMap(doc.data() as Map<String, dynamic>))
          .toList();
    } catch (e) {
      debugLog('Error searching students: $e');
      return [];
    }
  }

  // Get students by department
  Future<List<Student>> getStudentsByDepartment(String department) async {
    try {
      final querySnapshot = await _studentsCollection
          .where('department', isEqualTo: department)
          .get();

      return querySnapshot.docs
          .map((doc) => Student.fromMap(doc.data() as Map<String, dynamic>))
          .toList();
    } catch (e) {
      debugLog('Error getting students by department: $e');
      return [];
    }
  }

  // Get students by batch
  Future<List<Student>> getStudentsByBatch(String batch) async {
    try {
      final querySnapshot = await _studentsCollection
          .where('batch', isEqualTo: batch)
          .get();

      return querySnapshot.docs
          .map((doc) => Student.fromMap(doc.data() as Map<String, dynamic>))
          .toList();
    } catch (e) {
      debugLog('Error getting students by batch: $e');
      return [];
    }
  }

  // Stream of all students
  Stream<List<Student>> streamAllStudents() {
    return _studentsCollection.snapshots().map(
      (snapshot) => snapshot.docs
          .map((doc) => Student.fromMap(doc.data() as Map<String, dynamic>))
          .toList(),
    );
  }

  // Stream of students by department
  Stream<List<Student>> streamStudentsByDepartment(String department) {
    return _studentsCollection
        .where('department', isEqualTo: department)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((doc) => Student.fromMap(doc.data() as Map<String, dynamic>))
              .toList(),
        );
  }
}
