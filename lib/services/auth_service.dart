import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/student.dart';

class AuthService {
  static const String _loggedInKey = 'logged_in_student';
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  Map<String, dynamic>? _sessionUserData;

  static String emailFor(String input) {
    final id = input.trim().toLowerCase();
    if (id == 'admin')
      return const String.fromEnvironment(
        'ADMIN_EMAIL',
        defaultValue: 'admin@grade.com',
      );
    if (id.contains('@')) return id;
    return '${id.startsWith("bdu") ? id : "bdu$id"}@bdu.edu.et';
  }

  Future<Map<String, dynamic>?> _identity(User user) async {
    final token = await user.getIdTokenResult(true);
    if (token.claims?['admin'] == true)
      return {'role': 'admin', 'uid': user.uid, 'username': 'ADMIN'};
    final doc = await _firestore
        .collection('students')
        .doc(user.email!.split('@').first)
        .get(const GetOptions(source: Source.server));
    final data = doc.data();
    if (data == null || data['uid'] != user.uid || data['student_id'] != doc.id)
      return null;
    return {...(data..remove('password')), 'role': 'student'};
  }

  Future<String?> login(
    String id,
    String password, {
    bool remember = false,
  }) async {
    await logout();
    try {
      final result = await _auth.signInWithEmailAndPassword(
        email: emailFor(id),
        password: password,
      );
      final data = await _identity(result.user!);
      if (data == null) {
        await logout();
        return null;
      }
      if (remember)
        await (await SharedPreferences.getInstance()).setString(
          _loggedInKey,
          result.user!.uid,
        );
      _sessionUserData = data;
      return data['role'] as String;
    } on FirebaseException catch (e) {
      await logout();
      if (['unavailable', 'network-request-failed'].contains(e.code)) rethrow;
      return null;
    } catch (_) {
      await logout();
      rethrow;
    }
  }

  Future<void> logout() async {
    _sessionUserData = null;
    await _auth.signOut();
    await (await SharedPreferences.getInstance()).remove(_loggedInKey);
  }

  Future<Map<String, dynamic>?> getCurrentUser() async => _sessionUserData;

  Future<String?> getToken() async {
    final user = _auth.currentUser;
    return user?.getIdToken();
  }

  Future<bool> isLoggedIn() async {
    final prefs = await SharedPreferences.getInstance();
    final user = _auth.currentUser;
    if (user != null && prefs.getString(_loggedInKey) == user.uid) {
      _sessionUserData = await _identity(user);
      if (_sessionUserData != null) return true;
    }
    await logout();
    return false;
  }

  Future<bool> changePassword(String oldPassword, String newPassword) async {
    try {
      final user = _auth.currentUser;
      if (user == null) return false;

      final credential = EmailAuthProvider.credential(
        email: user.email!,
        password: oldPassword,
      );

      await user.reauthenticateWithCredential(credential);
      await user.updatePassword(newPassword);

      return true;
    } catch (e) {
      print('Change password error: $e');
      return false;
    }
  }

  Future<bool> updateStudent(Student updatedStudent) async {
    try {
      await _firestore
          .collection('students')
          .doc(updatedStudent.studentId)
          .update(updatedStudent.toMap());

      _sessionUserData = {...updatedStudent.toMap(), 'role': 'student'};
      return true;
    } catch (e) {
      print('Update student error: $e');
      return false;
    }
  }
}
