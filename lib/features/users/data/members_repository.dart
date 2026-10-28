import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/constants/app_constants.dart';
import '../domain/entities/app_role.dart';
import '../domain/entities/app_user.dart';

/// Lectura/escritura de roles en `companies/{id}/members/{uid}`.
class MembersRepository {
  MembersRepository({FirebaseFirestore? firestore})
      : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  String get companyId => AppConstants.companyDemoId;

  CollectionReference<Map<String, dynamic>> get _col =>
      _db.collection('companies').doc(companyId).collection('members');

  Future<AppUser?> getMember(String uid) async {
    final snap = await _col.doc(uid).get();
    if (!snap.exists || snap.data() == null) return null;
    return _fromDoc(uid, snap.data()!);
  }

  Stream<List<AppUser>> watchMembers() {
    return _col.snapshots().map((snap) {
      final list = [
        for (final doc in snap.docs) _fromDoc(doc.id, doc.data()),
      ]..sort((a, b) => a.email.compareTo(b.email));
      return list;
    });
  }

  Future<void> updateRole({
    required String uid,
    required AppRole role,
  }) async {
    await _col.doc(uid).set(
      {
        'role': role.name,
        'updatedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );
  }

  AppUser _fromDoc(String uid, Map<String, dynamic> data) {
    return AppUser(
      uid: uid,
      email: data['email'] as String? ?? '',
      displayName: (data['displayName'] as String?)?.trim().isNotEmpty == true
          ? data['displayName'] as String
          : (data['email'] as String? ?? 'Usuario'),
      role: AppRole.fromStorage(data['role'] as String? ?? 'cashier'),
      companyId: data['companyId'] as String? ?? companyId,
      businessIds: (data['businessIds'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      active: data['active'] as bool? ?? true,
    );
  }
}
