import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/services/demo_seed.dart';
import '../../users/domain/entities/app_role.dart';
import '../../users/domain/entities/app_user.dart';
import '../domain/repositories/auth_repository.dart';

/// Auth contra Firebase Auth + rol desde Firestore `members/{uid}`.
class FirebaseAuthRepository implements AuthRepository {
  FirebaseAuthRepository({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
  })  : _auth = auth ?? FirebaseAuth.instance,
        _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _db;

  @override
  bool get isDemoMode => false;

  @override
  Stream<AppUser?> authStateChanges() {
    return _auth.authStateChanges().asyncMap(_mapUser);
  }

  @override
  Future<AppUser?> currentUser() => _mapUser(_auth.currentUser);

  @override
  Future<AppUser> signInWithEmail({
    required String email,
    required String password,
  }) async {
    try {
      final credential = await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final user = await _mapUser(credential.user);
      if (user == null) {
        throw const AppFailure('Sesión sin usuario', code: 'auth/null-user');
      }
      return user;
    } on FirebaseAuthException catch (e) {
      throw AppFailure(
        e.message ?? 'Error de autenticación',
        code: e.code,
      );
    }
  }

  @override
  Future<void> sendPasswordReset(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim());
    } on FirebaseAuthException catch (e) {
      throw AppFailure(
        e.message ?? 'No se pudo enviar el correo de recuperación',
        code: e.code,
      );
    }
  }

  @override
  Future<void> signOut() => _auth.signOut();

  Future<AppUser?> _mapUser(User? firebaseUser) async {
    if (firebaseUser == null) return null;

    final fallback = AppUser(
      uid: firebaseUser.uid,
      email: firebaseUser.email ?? '',
      displayName: firebaseUser.displayName ??
          firebaseUser.email?.split('@').first ??
          'Usuario',
      role: AppRole.admin,
      companyId: AppConstants.companyDemoId,
      businessIds: DemoSeed.businesses.map((b) => b.id).toList(),
    );

    try {
      final snap = await _db
          .collection('companies')
          .doc(AppConstants.companyDemoId)
          .collection('members')
          .doc(firebaseUser.uid)
          .get();
      if (!snap.exists || snap.data() == null) {
        return fallback;
      }
      final data = snap.data()!;
      return AppUser(
        uid: firebaseUser.uid,
        email: (data['email'] as String?)?.isNotEmpty == true
            ? data['email'] as String
            : fallback.email,
        displayName: (data['displayName'] as String?)?.trim().isNotEmpty == true
            ? data['displayName'] as String
            : fallback.displayName,
        role: AppRole.fromStorage(data['role'] as String? ?? 'admin'),
        companyId: data['companyId'] as String? ?? AppConstants.companyDemoId,
        businessIds: (data['businessIds'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            fallback.businessIds,
        active: data['active'] as bool? ?? true,
      );
    } catch (e, st) {
      debugPrint('members load failed (usando perfil temporal): $e\n$st');
      return fallback;
    }
  }
}
