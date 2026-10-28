import 'dart:async';

import '../../../core/constants/app_constants.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/services/demo_seed.dart';
import '../../users/domain/entities/app_user.dart';
import '../domain/repositories/auth_repository.dart';

/// Auth en memoria para desarrollo sin proyecto Firebase.
class DemoAuthRepository implements AuthRepository {
  AppUser? _session;
  final _controller = StreamController<AppUser?>.broadcast();

  @override
  bool get isDemoMode => true;

  @override
  Stream<AppUser?> authStateChanges() async* {
    yield _session;
    yield* _controller.stream;
  }

  @override
  Future<AppUser?> currentUser() async => _session;

  @override
  Future<AppUser> signInWithEmail({
    required String email,
    required String password,
  }) async {
    final normalized = email.trim().toLowerCase();
    AppUser? match;
    for (final user in DemoSeed.users) {
      if (user.email.toLowerCase() == normalized) {
        match = user;
        break;
      }
    }

    if (match == null || password != AppConstants.demoPassword) {
      throw const AppFailure(
        'Credenciales inválidas. En modo demo usa admin@demo.local / demo1234',
        code: 'auth/invalid-credentials',
      );
    }

    _session = match;
    _controller.add(_session);
    return match;
  }

  @override
  Future<void> sendPasswordReset(String email) async {
    final exists = DemoSeed.users.any(
      (u) => u.email.toLowerCase() == email.trim().toLowerCase(),
    );
    if (!exists) {
      throw const AppFailure(
        'No hay un usuario demo con ese correo.',
        code: 'auth/user-not-found',
      );
    }
    // En demo solo simulamos el envío.
  }

  @override
  Future<void> signOut() async {
    _session = null;
    _controller.add(null);
  }

  void dispose() => _controller.close();
}
