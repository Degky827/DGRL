import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/debug_log.dart';
import '../../../auth/data/auth_repository.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../notifications/data/notification_service.dart';
import '../../data/gpa.dart';
import '../../data/grade_service.dart';
import '../../data/realtime_service.dart';
import '../../data/semesters.dart';
import '../../domain/models/course.dart';
import '../../domain/models/grade.dart';
import '../../domain/models/student.dart';

class StudentPortalState {
  const StudentPortalState({
    this.currentStudent,
    this.grades = const [],
    this.courses = const [],
    this.semesters = const [],
    this.selectedSemester = '',
    this.notifications = const [],
    this.unreadNotificationCount = 0,
    this.isLoading = false,
  });

  final Student? currentStudent;
  final List<Grade> grades;
  final List<Course> courses;
  final List<String> semesters;
  final String selectedSemester;
  final List<Notification> notifications;
  final int unreadNotificationCount;
  final bool isLoading;

  double? gpaFor(Iterable<Grade> items) => weightedGpa(items, courses);
  double? get cgpa => gpaFor(grades);
  double? get selectedGPA => gpaFor(getGradesForSemester(selectedSemester));

  List<Grade> getGradesForSemester(String semester) =>
      grades.where((g) => g.semester == semester).toList();

  Course? getCourseInfo(String courseCode) {
    for (final c in courses) {
      if (c.courseCode == courseCode) return c;
    }
    return null;
  }

  StudentPortalState copyWith({
    Student? currentStudent,
    bool clearStudent = false,
    List<Grade>? grades,
    List<Course>? courses,
    List<String>? semesters,
    String? selectedSemester,
    List<Notification>? notifications,
    int? unreadNotificationCount,
    bool? isLoading,
  }) {
    return StudentPortalState(
      currentStudent: clearStudent
          ? null
          : (currentStudent ?? this.currentStudent),
      grades: grades ?? this.grades,
      courses: courses ?? this.courses,
      semesters: semesters ?? this.semesters,
      selectedSemester: selectedSemester ?? this.selectedSemester,
      notifications: notifications ?? this.notifications,
      unreadNotificationCount:
          unreadNotificationCount ?? this.unreadNotificationCount,
      isLoading: isLoading ?? this.isLoading,
    );
  }
}

class StudentPortalNotifier extends Notifier<StudentPortalState> {
  late final GradeService _gradeService = GradeService();
  late final NotificationService _notificationService = NotificationService();
  late final RealtimeService _realtimeService = RealtimeService();
  final List<StreamSubscription<dynamic>> _subscriptions = [];

  @override
  StudentPortalState build() {
    ref.onDispose(_stopListeners);
    ref.listen<AsyncValue<AuthSession>>(authSessionProvider, (_, next) {
      final session = next.valueOrNull;
      if (session == null || !session.isAuthenticated || session.isAdmin) {
        _stopListeners();
        state = const StudentPortalState();
        return;
      }
      final student = session.student;
      if (student != null &&
          student.studentId != state.currentStudent?.studentId) {
        state = StudentPortalState(currentStudent: student);
        Future.microtask(() async {
          try {
            await loadStudentData();
          } catch (e) {
            debugLog('Offline: could not load student data: $e');
          }
          _initializeRealtimeListeners();
        });
      }
    });

    final initial = ref.read(authSessionProvider).valueOrNull;
    if (initial != null &&
        initial.isAuthenticated &&
        !initial.isAdmin &&
        initial.student != null) {
      Future.microtask(() async {
        try {
          await loadStudentData();
        } catch (e) {
          debugLog('Offline: could not load student data: $e');
        }
        _initializeRealtimeListeners();
      });
      return StudentPortalState(currentStudent: initial.student);
    }

    return const StudentPortalState();
  }

  Future<void> loadStudentData() async {
    final student = state.currentStudent;
    if (student == null) return;
    state = state.copyWith(isLoading: true);
    try {
      final (grades, courses) = await (
        _gradeService.getGradesForStudent(student.studentId),
        _gradeService.getAllCourses(),
      ).wait;
      if (state.currentStudent?.studentId != student.studentId) return;
      final terms = _computeTerms(grades, state.selectedSemester);
      state = state.copyWith(
        grades: grades,
        courses: courses,
        semesters: terms.semesters,
        selectedSemester: terms.selected,
        isLoading: false,
      );
    } catch (_) {
      state = state.copyWith(isLoading: false);
      rethrow;
    }
  }

  Future<void> loadNotifications() async {
    final id = state.currentStudent?.studentId;
    if (id == null) return;
    final notifications = await _notificationService.getNotifications(userId: id);
    final unread = await _notificationService.getUnreadCount(userId: id);
    state = state.copyWith(
      notifications: notifications,
      unreadNotificationCount: unread,
    );
  }

  Future<void> markNotificationAsRead(String notificationId) async {
    await _notificationService.markAsRead(notificationId);
    await loadNotifications();
  }

  Future<void> markAllNotificationsAsRead() async {
    await _notificationService.markAllAsRead(
      userId: state.currentStudent?.studentId,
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
      userId: state.currentStudent?.studentId ?? 'anonymous',
      type: type,
    );
    await loadNotifications();
  }

  void selectSemester(String semester) {
    if (state.currentStudent == null) return;
    state = state.copyWith(selectedSemester: semester);
  }

  Future<void> addGrade(Grade grade) async {
    await _gradeService.addGrade(grade);
    await loadStudentData();
    await loadNotifications();
  }

  Future<void> addCourse(Course course) async {
    await _gradeService.addCourse(course);
    final courses = await _gradeService.getAllCourses();
    state = state.copyWith(courses: courses);
    await loadNotifications();
  }

  Future<void> refreshStudentData() async {
    if (state.currentStudent == null) return;
    await loadStudentData();
  }

  Future<void> syncWithAdmin() async {
    if (state.currentStudent == null) return;
    await loadStudentData();
  }

  Future<void> updateStudentProfile({
    String? sex,
    String? phone,
    int? age,
    String? photoUrl,
  }) async {
    final student = state.currentStudent;
    if (student == null) throw StateError('Session expired');
    final updates = <String, dynamic>{
      if (sex != null && sex != student.sex) 'sex': sex,
      if (phone != student.phone) 'phone': phone,
      if (age != student.age) 'age': age,
      if (photoUrl != null && photoUrl != student.photoUrl)
        'photo_url': photoUrl,
    };
    if (updates.isEmpty) return;
    await _realtimeService.updateStudentWithSync(
      studentId: student.studentId,
      updates: updates,
    );
    final current = state.currentStudent;
    if (current == null || current.uid != student.uid) return;
    final updated = Student.fromMap({...current.toMap(), ...updates});
    state = state.copyWith(currentStudent: updated);
    ref.read(authSessionProvider.notifier).updateLocalStudent(updated);
  }

  Stream<DocumentSnapshot<Map<String, dynamic>>> getStudentDataStream() {
    final student = state.currentStudent;
    if (student == null) return const Stream.empty();
    return _realtimeService.listenToStudentData(student.studentId);
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> getStudentGradesStream() {
    final student = state.currentStudent;
    if (student == null) return const Stream.empty();
    return _realtimeService.listenToStudentGrades(student.studentId);
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> getCoursesStream() =>
      _realtimeService.listenToCourses();

  Stream<QuerySnapshot<Map<String, dynamic>>> getAdminNotificationsStream() =>
      _realtimeService.listenToAdminNotifications();

  Future<void> sendAdminNotification({
    required String title,
    required String message,
    String type = 'student_request',
  }) async {
    final student = state.currentStudent;
    if (student == null) return;
    await _realtimeService.sendNotificationToAdmin(
      title: title,
      message: message,
      studentId: student.studentId,
      type: type,
    );
  }

  Future<void> checkForAdminUpdates() async {
    final student = state.currentStudent;
    if (student == null) return;
    final hasUpdates = await _realtimeService.hasPendingUpdates(
      student.studentId,
    );
    if (hasUpdates) {
      await loadStudentData();
      await addNotification(
        title: 'Data Updated',
        message: 'Your academic data has been updated by the administrator',
        type: 'system_update',
      );
    }
  }

  ({List<String> semesters, String selected}) _computeTerms(
    List<Grade> grades,
    String currentSelected,
  ) {
    final semesters = grades.map((g) => g.semester).toSet().toList()
      ..sort(compareSemesters);
    final selected = semesters.contains(currentSelected)
        ? currentSelected
        : (semesters.lastOrNull ?? '');
    return (semesters: semesters, selected: selected);
  }

  void _stopListeners() {
    for (final sub in _subscriptions) {
      sub.cancel();
    }
    _subscriptions.clear();
  }

  void _initializeRealtimeListeners() {
    _stopListeners();
    if (state.currentStudent == null) return;

    _subscriptions.add(
      getStudentDataStream().listen((snapshot) {
        if (snapshot.exists && snapshot.data() != null) {
          state = state.copyWith(
            currentStudent: Student.fromMap(snapshot.data()!),
          );
        }
      }),
    );

    _subscriptions.add(
      getStudentGradesStream().listen((snapshot) {
        final grades = snapshot.docs
            .map((doc) => Grade.fromMap(doc.data()))
            .toList();
        final terms = _computeTerms(grades, state.selectedSemester);
        state = state.copyWith(
          grades: grades,
          semesters: terms.semesters,
          selectedSemester: terms.selected,
        );
      }),
    );

    _subscriptions.add(
      getCoursesStream().listen((snapshot) {
        final courses = snapshot.docs
            .map((doc) => Course.fromMap(doc.data()))
            .toList();
        state = state.copyWith(courses: courses);
      }),
    );
  }
}

final studentPortalProvider =
    NotifierProvider<StudentPortalNotifier, StudentPortalState>(
      StudentPortalNotifier.new,
    );
