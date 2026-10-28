import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../../../core/services/firebase_bootstrap.dart';
import '../domain/income_entry.dart';
import '../domain/receipt_voucher.dart';
import 'local_finance_store.dart';

/// Gastos e ingresos compartidos en tiempo real entre dispositivos.
class FinanceCloudRepository {
  FinanceCloudRepository({FirebaseFirestore? firestore})
      : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  bool get isAvailable {
    final bootstrap = FirebaseBootstrap.current;
    return bootstrap.isConfigured && !bootstrap.demoMode;
  }

  CollectionReference<Map<String, dynamic>> _incomes(String companyId) =>
      _db.collection('companies').doc(companyId).collection('incomes');

  CollectionReference<Map<String, dynamic>> _expenses(String companyId) =>
      _db.collection('companies').doc(companyId).collection('expenses');

  Stream<List<IncomeEntry>> watchIncomes(String companyId) {
    return _incomes(companyId).snapshots().map((snap) {
      final list = <IncomeEntry>[
        for (final doc in snap.docs)
          LocalFinanceStore.incomeFromJson({
            ...doc.data(),
            'id': doc.id,
          }),
      ];
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list;
    });
  }

  Stream<List<ReceiptVoucher>> watchExpenses(String companyId) {
    return _expenses(companyId).snapshots().map((snap) {
      final list = <ReceiptVoucher>[
        for (final doc in snap.docs)
          LocalFinanceStore.receiptFromJson({
            ...doc.data(),
            'id': doc.id,
          }),
      ];
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list;
    });
  }

  Future<void> upsertIncome(String companyId, IncomeEntry entry) async {
    if (!isAvailable) return;
    try {
      await _incomes(companyId).doc(entry.id).set(
            LocalFinanceStore.incomeToJson(entry),
            SetOptions(merge: true),
          );
    } catch (e, st) {
      debugPrint('upsertIncome: $e\n$st');
    }
  }

  Future<void> upsertExpense(String companyId, ReceiptVoucher voucher) async {
    if (!isAvailable) return;
    try {
      await _expenses(companyId).doc(voucher.id).set(
            LocalFinanceStore.receiptToJson(voucher),
            SetOptions(merge: true),
          );
    } catch (e, st) {
      debugPrint('upsertExpense: $e\n$st');
    }
  }

  /// Borra todos los ingresos y gastos de la compañía (panel a cero).
  /// Intenta `delete`; si las reglas lo niegan, anula con `update` (voided).
  Future<void> clearAllFinance(String companyId) async {
    if (!isAvailable) return;
    try {
      await _wipeCollection(_incomes(companyId));
      await _wipeCollection(_expenses(companyId));
    } catch (e, st) {
      debugPrint('clearAllFinance: $e\n$st');
      rethrow;
    }
  }

  Future<void> _wipeCollection(
    CollectionReference<Map<String, dynamic>> col,
  ) async {
    const batchSize = 400;
    while (true) {
      final snap = await col.limit(batchSize).get();
      if (snap.docs.isEmpty) return;

      // 1) Intentar borrado real.
      try {
        final batch = _db.batch();
        for (final doc in snap.docs) {
          batch.delete(doc.reference);
        }
        await batch.commit();
        if (snap.docs.length < batchSize) return;
        continue;
      } catch (e) {
        debugPrint('wipe delete failed, soft-void: $e');
      }

      // 2) Fallback: anular (update permitido a cualquier miembro).
      final voidBatch = _db.batch();
      for (final doc in snap.docs) {
        voidBatch.set(
          doc.reference,
          {
            'voided': true,
            'totalCents': 0,
            'paidCents': 0,
            'collectedCents': 0,
          },
          SetOptions(merge: true),
        );
      }
      await voidBatch.commit();
      return;
    }
  }
}
