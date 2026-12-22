import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grade/app/app.dart';
import 'package:grade/features/auth/data/auth_repository.dart';
import 'package:grade/features/auth/presentation/providers/auth_provider.dart';
import 'package:grade/features/auth/presentation/screens/login_screen.dart';

class _SignedOutAuthNotifier extends AuthSessionNotifier {
  @override
  Future<AuthSession> build() async => const AuthSession.unauthenticated();
}

void main() {
  testWidgets('sign-in appears without a forced splash delay', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authSessionProvider.overrideWith(_SignedOutAuthNotifier.new),
        ],
        child: const DGRLApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
  });
}
