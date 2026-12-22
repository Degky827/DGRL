import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/auth_repository.dart';

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository();
});

final firebaseAuthStateProvider = StreamProvider<User?>((ref) {
  return ref.watch(authRepositoryProvider).authStateChanges;
});

class AuthSessionNotifier extends AsyncNotifier<AuthSession> {
  @override
  Future<AuthSession> build() {
    return ref.read(authRepositoryProvider).restoreSession();
  }

  Future<String?> login(
    String id,
    String password, {
    bool remember = false,
  }) async {
    final repo = ref.read(authRepositoryProvider);
    final session = await repo.signIn(id, password, remember: remember);
    if (session == null) {
      state = const AsyncData(AuthSession.unauthenticated());
      return null;
    }
    state = AsyncData(session);
    return session.isAdmin ? 'admin' : 'student';
  }

  Future<void> logout() async {
    await ref.read(authRepositoryProvider).signOut();
    state = const AsyncData(AuthSession.unauthenticated());
  }

  void updateLocalStudent(dynamic student) {
    final current = state.valueOrNull;
    if (current == null || current.isAdmin) return;
    state = AsyncData(
      AuthSession(uid: current.uid, isAdmin: false, student: student),
    );
  }
}

final authSessionProvider =
    AsyncNotifierProvider<AuthSessionNotifier, AuthSession>(
      AuthSessionNotifier.new,
    );
