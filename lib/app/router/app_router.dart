import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/admin/presentation/screens/admin_panel_screen.dart';
import '../../features/auth/data/auth_repository.dart';
import '../../features/auth/presentation/providers/auth_provider.dart';
import '../../features/auth/presentation/screens/forgot_password_screen.dart';
import '../../features/auth/presentation/screens/login_screen.dart';
import '../../features/auth/presentation/screens/splash_screen.dart';
import '../../features/student/presentation/screens/main_screen.dart';

class AppRoutes {
  static const splash = '/splash';
  static const login = '/login';
  static const forgotPassword = '/forgot-password';
  static const student = '/student';
  static const admin = '/admin';

  static const studentSections = [
    'dashboard',
    'grades',
    'gpa',
    'history',
    'profile',
    'pdf-report',
    'analytics',
    'calendar',
    'attendance',
    'registration',
    'clearance',
    'messages',
    'alerts',
  ];

  static String studentSectionPath(int index) {
    final slug = (index >= 0 && index < studentSections.length)
        ? studentSections[index]
        : studentSections.first;
    return '$student/$slug';
  }

  static int studentSectionIndex(String? slug) {
    if (slug == null) return 0;
    final i = studentSections.indexOf(slug);
    return i >= 0 ? i : 0;
  }
}

class _RouterRefreshNotifier extends ChangeNotifier {
  _RouterRefreshNotifier(Ref ref) {
    _sub = ref.listen<AsyncValue<AuthSession>>(
      authSessionProvider,
      (_, _) => notifyListeners(),
    );
  }

  late final ProviderSubscription<AsyncValue<AuthSession>> _sub;

  @override
  void dispose() {
    _sub.close();
    super.dispose();
  }
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _RouterRefreshNotifier(ref);
  ref.onDispose(refreshNotifier.dispose);

  return GoRouter(
    initialLocation: AppRoutes.splash,
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final authAsync = ref.read(authSessionProvider);
      final location = state.matchedLocation;

      if (authAsync.isLoading && !authAsync.hasValue) {
        return location == AppRoutes.splash ? null : AppRoutes.splash;
      }

      final session =
          authAsync.valueOrNull ?? const AuthSession.unauthenticated();
      final isPublicRoute =
          location == AppRoutes.login ||
          location == AppRoutes.forgotPassword;

      if (!session.isAuthenticated) {
        return isPublicRoute ? null : AppRoutes.login;
      }

      if (session.isAdmin) {
        if (location == AppRoutes.splash ||
            isPublicRoute ||
            location.startsWith(AppRoutes.student)) {
          return AppRoutes.admin;
        }
        return null;
      }

      if (location == AppRoutes.splash ||
          isPublicRoute ||
          location == AppRoutes.admin) {
        return AppRoutes.student;
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/',
        redirect: (_, _) => AppRoutes.splash,
      ),
      GoRoute(
        path: AppRoutes.splash,
        builder: (_, _) => const SplashScreen(),
      ),
      GoRoute(
        path: AppRoutes.login,
        builder: (_, _) => const LoginScreen(),
      ),
      GoRoute(
        path: AppRoutes.forgotPassword,
        builder: (_, _) => const ForgotPasswordScreen(),
      ),
      GoRoute(
        path: AppRoutes.student,
        builder: (_, _) => const MainScreen(),
        routes: [
          GoRoute(
            path: ':section',
            builder: (_, state) => MainScreen(
              initialIndex: AppRoutes.studentSectionIndex(
                state.pathParameters['section'],
              ),
            ),
          ),
        ],
      ),
      GoRoute(
        path: AppRoutes.admin,
        builder: (_, _) => const AdminPanelScreen(),
      ),
    ],
  );
});
