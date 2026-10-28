import '../../../users/domain/entities/app_user.dart';

/// Contrato de autenticación (Firebase o demo).
abstract class AuthRepository {
  Stream<AppUser?> authStateChanges();
  Future<AppUser?> currentUser();
  Future<AppUser> signInWithEmail({
    required String email,
    required String password,
  });
  Future<void> sendPasswordReset(String email);
  Future<void> signOut();
  bool get isDemoMode;
}
