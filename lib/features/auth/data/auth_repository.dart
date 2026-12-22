import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/config/app_config.dart';
import '../../../core/utils/debug_log.dart';
import '../../student/domain/models/student.dart';

class AuthSession {
  const AuthSession({
    this.uid,
    this.isAdmin = false,
    this.student,
  });

  const AuthSession.unauthenticated()
    : uid = null,
      isAdmin = false,
      student = null;

  final String? uid;
  final bool isAdmin;
  final Student? student;

  bool get isAuthenticated => uid != null && (isAdmin || student != null);
}

class AuthRepository {
  AuthRepository({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
  }) : _auth = auth ?? FirebaseAuth.instance,
       _firestore = firestore ?? FirebaseFirestore.instance;

  static const String _loggedInKey = 'logged_in_student';

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  Stream<User?> get authStateChanges => _auth.authStateChanges();

  User? get currentUser => _auth.currentUser;

  static String emailFor(String input) {
    final id = input.trim().toLowerCase();
    if (id == 'admin') return AppConfig.adminEmail;
    if (id.contains('@')) return id;
    return '${id.startsWith("bdu") ? id : "bdu$id"}@bdu.edu.et';
  }

  Future<AuthSession?> resolveIdentity(User user) async {
    final token = await user.getIdTokenResult(true);
    if (token.claims?['admin'] == true) {
      return AuthSession(uid: user.uid, isAdmin: true);
    }
    final email = user.email;
    if (email == null || !email.contains('@')) return null;
    final doc = await _firestore
        .collection('students')
        .doc(email.split('@').first)
        .get(const GetOptions(source: Source.server));
    final data = doc.data();
    if (data == null ||
        data['uid'] != user.uid ||
        data['student_id'] != doc.id) {
      return null;
    }
    final sanitized = Map<String, dynamic>.from(data)..remove('password');
    return AuthSession(
      uid: user.uid,
      isAdmin: false,
      student: Student.fromMap(sanitized),
    );
  }

  Future<AuthSession> restoreSession() async {
    final prefs = await SharedPreferences.getInstance();
    final user = await _auth.authStateChanges().first;
    if (user != null && prefs.getString(_loggedInKey) == user.uid) {
      final session = await resolveIdentity(user);
      if (session != null) return session;
    }
    await signOut();
    return const AuthSession.unauthenticated();
  }

  /// Signs in and returns the resolved [AuthSession], or `null` for invalid credentials.
  Future<AuthSession?> signIn(
    String id,
    String password, {
    bool remember = false,
  }) async {
    await signOut();
    try {
      if (kIsWeb) {
        await _auth.setPersistence(
          remember ? Persistence.LOCAL : Persistence.NONE,
        );
      }
      final result = await _auth.signInWithEmailAndPassword(
        email: emailFor(id),
        password: password,
      );
      final session = await resolveIdentity(result.user!);
      if (session == null) {
        throw FirebaseException(
          plugin: 'firebase_auth',
          code: 'profile-unlinked',
        );
      }
      if (remember) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_loggedInKey, result.user!.uid);
      }
      return session;
    } on FirebaseException catch (e) {
      await signOut();
      if (const [
        'invalid-credential',
        'wrong-password',
        'user-not-found',
        'invalid-email',
        'invalid-login-credentials',
      ].contains(e.code)) {
        return null;
      }
      rethrow;
    } catch (_) {
      await signOut();
      rethrow;
    }
  }

  Future<void> signOut() async {
    await _auth.signOut();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_loggedInKey);
  }

  Future<String?> getToken() => _auth.currentUser?.getIdToken() ?? Future.value();

  Future<void> changePassword(String oldPassword, String newPassword) async {
    final user = _auth.currentUser;
    if (user == null || user.email == null) {
      throw FirebaseAuthException(code: 'requires-recent-login');
    }
    final credential = EmailAuthProvider.credential(
      email: user.email!,
      password: oldPassword,
    );
    await user.reauthenticateWithCredential(credential);
    await user.updatePassword(newPassword);
  }

  Future<void> sendPasswordResetEmail(String idOrEmail) {
    return _auth.sendPasswordResetEmail(email: emailFor(idOrEmail));
  }

  Future<bool> updateStudent(Student updatedStudent) async {
    try {
      await _firestore
          .collection('students')
          .doc(updatedStudent.studentId)
          .update(updatedStudent.toMap());
      return true;
    } catch (e) {
      debugLog('Update student error: $e');
      return false;
    }
  }
}
