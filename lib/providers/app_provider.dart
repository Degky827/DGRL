import 'dart:async';
import '../services/gpa.dart';
import 'package:flutter/foundation.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/student.dart';
import '../models/grade.dart';
import '../models/course.dart';
import '../services/auth_service.dart';
import '../services/grade_service.dart';
import '../services/notification_service.dart';
import '../services/realtime_service.dart';

class AppProvider with ChangeNotifier {
  final AuthService _authService = AuthService();
  final GradeService _gradeService = GradeService();
  final NotificationService _notificationService = NotificationService();
  final RealtimeService _realtimeService = RealtimeService();

  Student? _currentStudent;
  List<Grade> _grades = [];
  List<String> _semesters = [];
  String _selectedSemester = '';
  bool _isLoading = false;
  bool _isLoggedIn = false;
  bool _isAdmin = false;
  bool get isAdmin => _isLoggedIn && _isAdmin;
  List<Course> _courses = [];
  List<Notification> _notifications = [];
  int _unreadNotificationCount = 0;
  String _appTheme = 'system';

  Student? get currentStudent => _currentStudent;
  List<Grade> get grades => _grades;
  List<String> get semesters => _semesters;
  double? gpaFor(Iterable<Grade> grades) => weightedGpa(grades, _courses);
  double? get cgpa => gpaFor(_grades);
  double? get selectedGPA => gpaFor(getGradesForSemester(_selectedSemester));
  String get selectedSemester => _selectedSemester;
  bool get isLoading => _isLoading;
  bool get isLoggedIn => _isLoggedIn;
  List<Course> get courses => _courses;
  List<Notification> get notifications => _notifications;
  int get unreadNotificationCount => _unreadNotificationCount;
  AuthService get authService => _authService;
  String get appTheme => _appTheme;

  void setTheme(String theme) {
    _appTheme = theme;
    notifyListeners();
  }

  Future<void> initialize() async {
    _isLoading = true;
    Future.microtask(() => notifyListeners());

    try {
      _isLoggedIn = await _authService.isLoggedIn();

      if (_isLoggedIn) {
        final userData = await _authService.getCurrentUser();
        _isAdmin = userData?['role'] == 'admin';
        if (userData != null && userData['student_id'] != null) {
          _currentStudent = Student.fromMap(userData);
          try {
            await loadStudentData();
          } catch (e) {
            print('Offline: could not load student data: $e');
          }
          initializeRealtimeListeners();
        }
      }
    } catch (_) {
      _isLoggedIn = false;
      _currentStudent = null;
    } finally {
      _isLoading = false;
      Future.microtask(() => notifyListeners());
    }
  }

  /// Returns 'student', 'admin', or null on failure.
  Future<String?> login(
    String id,
    String password, {
    bool remember = false,
  }) async {
    _isLoading = true;
    notifyListeners();

    try {
      final role = await _authService.login(id, password, remember: remember);

      _isAdmin = role == 'admin';
      if (role != null) {
        final userData = await _authService.getCurrentUser();
        if (userData != null) {
          if (role == 'student') {
            _currentStudent = Student.fromMap(userData);
            try {
              await loadStudentData();
            } catch (e) {
              print('Offline: could not load student data: $e');
            }
            initializeRealtimeListeners();
          } else {
            _currentStudent = null;
          }
        }
        _isLoggedIn = true;
      }

      _isLoading = false;
      notifyListeners();
      return role;
    } catch (e) {
      _isLoading = false;
      notifyListeners();
      rethrow;
    }
  }

  Future<void> logout() async {
    _stopListeners();
    _courses = [];
    _notifications = [];
    _unreadNotificationCount = 0;
    await _authService.logout();
    _currentStudent = null;
    _grades = [];
    _semesters = [];

    _selectedSemester = '';

    _isLoggedIn = false;
    notifyListeners();
  }

  Future<void> loadStudentData() async {
    if (_currentStudent == null) return;

    _grades = await _gradeService.getGradesForStudent(
      _currentStudent!.studentId,
    );
    _syncTerms();

    _courses = await _gradeService.getAllCourses();

    if (_semesters.isNotEmpty) {
      _selectedSemester = _semesters.last;
    }

    await loadNotifications();

    notifyListeners();
  }

  Future<void> loadNotifications() async {
    final id = _currentStudent?.studentId;
    if (id == null) return;
    _notifications = await _notificationService.getNotifications(userId: id);
    _unreadNotificationCount = await _notificationService.getUnreadCount(
      userId: id,
    );
    notifyListeners();
  }

  Future<void> markNotificationAsRead(String notificationId) async {
    await _notificationService.markAsRead(notificationId);
    await loadNotifications();
  }

  Future<void> markAllNotificationsAsRead() async {
    await _notificationService.markAllAsRead(
      userId: _currentStudent?.studentId,
    );
    await loadNotifications();
  }

  Future<void> addNotification({
    required String title,
    required String message,
    String type = 'system',
  }) async {
    await _notificationService.addNotification(
      title: title,
      message: message,
      userId: _currentStudent?.studentId ?? 'anonymous',
      type: type,
    );
    await loadNotifications();
  }

  Future<void> selectSemester(String semester) async {
    if (_currentStudent == null) return;

    _selectedSemester = semester;

    notifyListeners();
  }

  List<Grade> getGradesForSemester(String semester) {
    return _grades.where((g) => g.semester == semester).toList();
  }

  Course? getCourseInfo(String courseCode) {
    try {
      return _courses.firstWhere((c) => c.courseCode == courseCode);
    } catch (_) {
      return null;
    }
  }

  Future<void> addGrade(Grade grade) async {
    await _gradeService.addGrade(grade);
    await loadStudentData();

    // Refresh notifications to show new grade notification
    await loadNotifications();
  }

  Future<void> addCourse(Course course) async {
    await _gradeService.addCourse(course);
    _courses = await _gradeService.getAllCourses();

    // Refresh notifications to show new course notification
    await loadNotifications();

    notifyListeners();
  }

  // Method to refresh all student data (called when admin adds data)
  Future<void> refreshStudentData() async {
    if (_currentStudent == null) return;

    await loadStudentData();
  }

  // Real-time data synchronization
  Future<void> syncWithAdmin() async {
    if (_currentStudent == null) return;

    // Reload grades, courses, and notifications
    await loadStudentData();
  }

  Future<void> updateStudentProfile({
    String? fullName,
    String? sex,
    String? phone,
    int? age,
    String? photoUrl,
  }) async {
    if (_currentStudent == null) return;

    final updates = <String, dynamic>{
      'full_name': fullName ?? _currentStudent!.fullName,
      'sex': sex ?? _currentStudent!.sex,
      'phone': phone ?? _currentStudent!.phone,
      'age': age ?? _currentStudent!.age,
    };
    // Use the provided photoUrl even if null (to clear the photo)
    if (updates.containsKey('photo_url') ||
        photoUrl != _currentStudent!.photoUrl) {
      updates['photo_url'] = photoUrl;
    }

    final updatedStudent = _currentStudent!.copyWith(
      fullName: fullName,
      sex: sex,
      phone: phone,
      age: age,
      photoUrl: photoUrl,
    );

    try {
      await _realtimeService.updateStudentWithSync(
        studentId: _currentStudent!.studentId,
        updates: updates,
      );

      _currentStudent = updatedStudent;
      notifyListeners();
    } catch (e) {
      rethrow;
    }
  }

  // Real-time data sync methods
  Stream<DocumentSnapshot<Map<String, dynamic>>> getStudentDataStream() {
    if (_currentStudent == null) {
      return const Stream.empty();
    }
    return _realtimeService.listenToStudentData(_currentStudent!.studentId);
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> getStudentGradesStream() {
    if (_currentStudent == null) {
      return const Stream.empty();
    }
    return _realtimeService.listenToStudentGrades(_currentStudent!.studentId);
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> getCoursesStream() {
    return _realtimeService.listenToCourses();
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> getAdminNotificationsStream() {
    return _realtimeService.listenToAdminNotifications();
  }

  Future<void> sendAdminNotification({
    required String title,
    required String message,
    String type = 'student_request',
  }) async {
    if (_currentStudent == null) return;

    await _realtimeService.sendNotificationToAdmin(
      title: title,
      message: message,
      studentId: _currentStudent!.studentId,
      type: type,
    );
  }

  // Check for real-time updates from admin
  Future<void> checkForAdminUpdates() async {
    if (_currentStudent == null) return;

    final hasUpdates = await _realtimeService.hasPendingUpdates(
      _currentStudent!.studentId,
    );
    if (hasUpdates) {
      // Refresh data if there are pending updates
      await loadStudentData();

      // Add notification about the update
      await addNotification(
        title: 'Data Updated',
        message: 'Your academic data has been updated by the administrator',
        type: 'system_update',
      );
    }
  }

  final _subscriptions = <StreamSubscription<dynamic>>[];
  void _syncTerms() {
    _semesters = _grades.map((g) => g.semester).toSet().toList()..sort();
    if (!_semesters.contains(_selectedSemester))
      _selectedSemester = _semesters.lastOrNull ?? '';
  }

  void _stopListeners() {
    for (final sub in _subscriptions) {
      sub.cancel();
    }
    _subscriptions.clear();
  }

  @override
  void dispose() {
    _stopListeners();
    super.dispose();
  }

  void initializeRealtimeListeners() {
    _stopListeners();
    if (_currentStudent == null) return;
    // Listen for student data changes
    _subscriptions.add(
      getStudentDataStream().listen((snapshot) {
        if (snapshot.exists) {
          final data = snapshot.data()!;
          _currentStudent = Student.fromMap(data);
          notifyListeners();
        }
      }),
    );

    // Listen for grade changes
    _subscriptions.add(
      getStudentGradesStream().listen((snapshot) {
        _grades = snapshot.docs
            .map((doc) => Grade.fromMap(doc.data()))
            .toList();
        _syncTerms();
        notifyListeners();
      }),
    );

    // Listen for course changes
    _subscriptions.add(
      getCoursesStream().listen((snapshot) {
        _courses = snapshot.docs
            .map((doc) => Course.fromMap(doc.data()))
            .toList();
        notifyListeners();
      }),
    );
  }
}
