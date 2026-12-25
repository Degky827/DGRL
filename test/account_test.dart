import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grade/core/utils/account_validation.dart';
import 'package:grade/core/utils/validation.dart';
import 'package:grade/features/student/data/image_upload_service.dart';
import 'package:grade/features/auth/presentation/widgets/password_form.dart';
import 'package:grade/features/auth/presentation/screens/forgot_password_screen.dart';

void main() {
  testWidgets('recovery can be cancelled without submitting', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (ctx) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.push(
                ctx,
                MaterialPageRoute(builder: (_) => const ForgotPasswordScreen()),
              ),
              child: const Text('Recover'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Recover'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Back to sign in'));
    await tester.tap(find.text('Back to sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Recover'), findsOneWidget);
  });
  test('age is optional and must be a positive decimal integer', () {
    expect(ageError(''), isNull);
    expect(ageError('19'), isNull);
    for (final age in ['0', '-4', '0x12', '1.75']) {
      expect(ageError(age), isNotNull);
    }
  });
  test('centralized form validators enforce bdu IDs, courses, credits, and scores', () {
    expect(studentIdError('bdu1401234'), isNull);
    expect(studentIdError('1401234'), isNull);
    expect(studentIdError(''), isNotNull);
    expect(studentIdError('bdu'), isNotNull);
    expect(studentIdError('bdu/123'), isNotNull);
    expect(studentIdError('1401234', allowAutoPrefix: false), isNotNull);

    expect(requiredTextError('CS', 'Department'), isNull);
    expect(requiredTextError('   ', 'Department'), isNotNull);

    expect(emailError('student@bdu.edu.et'), isNull);
    expect(emailError('bad-email'), isNotNull);

    expect(courseCodeError('CS101'), isNull);
    expect(courseCodeError('CS/101'), isNotNull);
    expect(courseCodeError('A'), isNotNull);

    expect(creditsError('3'), isNull);
    expect(creditsError('0'), isNotNull);
    expect(creditsError('31'), isNotNull);

    expect(scoreError('45.5'), isNull);
    expect(scoreError('-1'), isNotNull);
    expect(scoreError('101'), isNotNull);
  });
  test(
    'recovery accepts university IDs, administrator and valid email forms',
    () {
      for (final value in ['BDU123', '123', 'admin', 'user@example.test']) {
        expect(recoveryError(value), isNull);
      }
      for (final value in [
        ' ',
        'bdu',
        'bdu#',
        'x@',
        'x@@example.com',
        'foo bar',
      ]) {
        expect(recoveryError(value), isNotNull);
      }
    },
  );
  test('phone may be blank, local or international', () {
    for (final value in ['', '0912345678', '+251 91 234 5678']) {
      expect(phoneError(value), isNull);
    }
    for (final value in ['123', 'not a number', '++25500000000']) {
      expect(phoneError(value), isNotNull);
    }
  });
  test('password comparison preserves spaces and rejects reuse', () {
    expect(passwordError(' secret', 'secret', 'secret'), isNull);
    expect(passwordError('secret', 'secret', 'secret'), isNotNull);
    expect(passwordError('old', 'secret ', 'secret'), isNotNull);
    expect(passwordError('old', '      ', '      '), isNotNull);
  });
  test('image type is detected from bytes', () {
    expect(profileImageType(Uint8List(12)), isNull);
    expect(
      profileImageType(
        Uint8List.fromList([255, 216, 255, ...List.filled(10, 0)]),
      ),
      'jpeg',
    );
    expect(profileImageType(Uint8List(5242881)), isNull);
  });
  testWidgets('invalid recovery input stays on the form', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: ForgotPasswordScreen()));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'bad@');
    await tester.ensureVisible(find.text('SUBMIT REQUEST'));
    await tester.tap(find.text('SUBMIT REQUEST'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a valid email address'), findsOneWidget);
  });
  testWidgets('unmatched passwords stop before Firebase', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: PasswordForm())),
    );
    for (final (i, s) in ['current', 'new password', 'wrong'].indexed) {
      await tester.enterText(find.byType(TextField).at(i), s);
    }
    await tester.tap(find.text('Update Password'));
    await tester.pump();
    expect(find.text('New passwords do not match'), findsOneWidget);
  });
}
