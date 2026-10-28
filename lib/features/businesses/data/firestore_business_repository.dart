import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/services/demo_seed.dart';
import '../domain/entities/business.dart';
import '../domain/repositories/business_repository.dart';

/// Negocios desde Firestore; si la colección está vacía, usa la semilla local.
class FirestoreBusinessRepository implements BusinessRepository {
  FirestoreBusinessRepository({FirebaseFirestore? firestore})
      : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> _businesses(String companyId) =>
      _db.collection('companies').doc(companyId).collection('businesses');

  @override
  Future<Company?> getCompany(String companyId) async {
    final snap = await _db.collection('companies').doc(companyId).get();
    if (!snap.exists || snap.data() == null) {
      if (companyId == DemoSeed.company.id) return DemoSeed.company;
      return null;
    }
    final d = snap.data()!;
    return Company(
      id: d['id'] as String? ?? companyId,
      name: d['name'] as String? ?? 'RP One',
      legalName: d['legalName'] as String? ?? d['name'] as String? ?? 'RP One',
      active: d['active'] as bool? ?? true,
    );
  }

  List<Business> _parseDocs(
    String companyId,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
  ) {
    final list = <Business>[
      for (final doc in docs)
        Business.fromMap({
          ...doc.data(),
          'id': doc.id,
          'companyId': doc.data()['companyId'] ?? companyId,
        }),
    ];
    return list.where((b) => b.active).toList()
      ..sort((a, b) => a.name.compareTo(b.name));
  }

  @override
  Future<List<Business>> listBusinesses(String companyId) async {
    try {
      final snap = await _businesses(companyId).get();
      if (snap.docs.isEmpty) {
        return DemoSeed.businesses
            .where((b) => b.companyId == companyId && b.active)
            .toList();
      }
      return _parseDocs(companyId, snap.docs);
    } catch (_) {
      return DemoSeed.businesses
          .where((b) => b.companyId == companyId && b.active)
          .toList();
    }
  }

  @override
  Stream<List<Business>> watchBusinesses(String companyId) {
    return _businesses(companyId).snapshots().map((snap) {
      if (snap.docs.isEmpty) {
        return DemoSeed.businesses
            .where((b) => b.companyId == companyId && b.active)
            .toList();
      }
      return _parseDocs(companyId, snap.docs);
    });
  }
}
