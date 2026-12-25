import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grade/features/auth/data/auth_repository.dart';
import 'package:grade/features/auth/presentation/providers/auth_provider.dart';
import 'package:grade/features/auth/presentation/screens/login_screen.dart';
import 'package:grade/features/pdf/data/transcript.dart';
import 'package:grade/features/student/domain/models/grade.dart';
import 'package:grade/features/student/domain/models/student.dart';
import 'package:grade/features/student/presentation/providers/student_portal_provider.dart';
import 'package:grade/features/student/presentation/screens/dashboard_screen.dart';

final _sampleStudent = Student.fromMap({
  'full_name': 'Taylor',
  'student_id': 'bdu123',
});

final _sampleGrades = [
  Grade.create(
    studentId: 'bdu123',
    courseCode: 'CS101',
    semester: 'Spring 2024',
    midScore: 20,
    assignmentScore: 15,
    finalScore: 50,
  ),
];

class _FakePortalState extends StudentPortalState {
  _FakePortalState()
    : super(
        currentStudent: _sampleStudent,
        grades: _sampleGrades,
        semesters: const ['Spring 2024'],
        selectedSemester: 'Spring 2024',
      );

  @override
  double? get cgpa => 3.42;

  @override
  double? get selectedGPA => 3.57;

  @override
  double? gpaFor(Iterable<Grade> items) => 3.57;
}

class _FakePortalNotifier extends StudentPortalNotifier {
  @override
  StudentPortalState build() => _FakePortalState();
}

class _FakeAuthNotifier extends AuthSessionNotifier {
  @override
  Future<AuthSession> build() async =>
      AuthSession(uid: 'u1', isAdmin: false, student: _sampleStudent);
}

Widget _portalApp(Widget home) => ProviderScope(
  overrides: [
    authSessionProvider.overrideWith(_FakeAuthNotifier.new),
    studentPortalProvider.overrideWith(_FakePortalNotifier.new),
  ],
  child: MaterialApp(home: home),
);

void main() {
  testWidgets(
    'Profile settings inherits Material styles and fits a narrow phone',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        _portalApp(const EnhancedStudentDashboard(initialIndex: 4)),
      );
      await tester.pumpAndSettle();
      final settings = find.text('Profile settings');
      await tester.ensureVisible(settings);
      await tester.tap(settings);
      await tester.pumpAndSettle();
      expect(find.text('Student Profile'), findsOneWidget);
      expect(find.text('Spring 2024'), findsOneWidget);
      final style = DefaultTextStyle.of(
        tester.element(find.text('Edit')),
      ).style;
      expect(style.decoration, isNot(TextDecoration.underline));
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      expect(find.text('Full Name'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(settings, findsOneWidget);
    },
  );

  testWidgets('Sign-in validates empty credentials on mobile', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 760);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(_portalApp(const LoginScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Enter an email or university ID'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Request an account opens form with email fallback', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 800);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(_portalApp(const LoginScreen()));
    await tester.pumpAndSettle();
    final requestBtn = find.text('Request an account');
    await tester.ensureVisible(requestBtn);
    await tester.tap(requestBtn);
    await tester.pumpAndSettle();
    expect(find.text('Request an Account'), findsOneWidget);
    expect(find.text('Full Name *'), findsOneWidget);
    expect(find.text('University / Student ID *'), findsOneWidget);
    expect(find.text('Contact Email *'), findsOneWidget);
    expect(find.text('Submit Request'), findsOneWidget);
    expect(find.text('Email support instead'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('all-semester transcript produces PDF bytes', () async {
    final bytes = await transcript(_FakePortalState());
    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
  });

  for (final n in [1, 2, 3, 4, 5, 6]) {
    testWidgets('narrow screen section $n', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 700);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        _portalApp(EnhancedStudentDashboard(initialIndex: n)),
      );
      await tester.pumpAndSettle();
      expect(find.text(titles[n]), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  for (final width in [320.0, 1250.0]) {
    testWidgets('Dashboard and results at $width', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 950);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(_portalApp(const EnhancedStudentDashboard()));
      await tester.pumpAndSettle();
      expect(find.text('Quick Actions'), findsOneWidget);
      expect(find.text('3.42'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('View semester results'));
      await tester.pumpAndSettle();
      expect(find.text('All Semesters'), findsOneWidget);
      expect(tester.takeException(), isNull);
      if (width > 1000) {
        for (final w in [320.0, 1250.0]) {
          tester.view.physicalSize = Size(w, 950);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
        for (final n in [
          'GPA / CGPA',
          'History',
          'Profile',
          'PDF Report',
          'Analytics',
          'Dashboard',
        ]) {
          await tester.tap(find.text(n).first);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
      } else {
        await tester.tap(find.byIcon(Icons.menu));
        await tester.pumpAndSettle();
        expect(find.text('Registration'), findsOneWidget);
      }
    });
  }
}
