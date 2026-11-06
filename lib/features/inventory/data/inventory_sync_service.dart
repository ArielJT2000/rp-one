import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';

import '../../../core/services/firebase_bootstrap.dart';
import '../domain/inventory_item.dart';

/// Sync inventario → Google Sheets (pestaña Inventario + Mes Año inventario).
class InventorySyncService {
  InventorySyncService({FirebaseFunctions? functions})
    : _functions =
          functions ?? FirebaseFunctions.instanceFor(region: 'us-central1');

  final FirebaseFunctions _functions;

  bool get canSync =>
      FirebaseBootstrap.current.isConfigured &&
      !FirebaseBootstrap.current.demoMode;

  String _businessName(String businessId) =>
      InventoryBusinessIds.label(businessId);

  String _dateIso(DateTime d) {
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '$y-$m-$day';
  }

  /// Actualiza stock; si hay movimiento, también append al log mensual.
  Future<void> syncItem({
    required String businessId,
    required InventoryItem item,
    String? movementId,
    InventoryMoveType? moveType,
    double? moveQuantity,
    String? reason,
    String? note,
    String? userLabel,
    DateTime? moveAt,
  }) async {
    if (!canSync) return;
    if (!InventoryBusinessIds.isSupported(businessId)) return;

    try {
      final callable = _functions.httpsCallable(
        'syncInventoryToSheet',
        options: HttpsCallableOptions(timeout: const Duration(seconds: 45)),
      );
      final now = DateTime.now();
      await callable.call(<String, dynamic>{
        'businessId': businessId,
        'businessName': _businessName(businessId),
        'itemId': item.id,
        'name': item.name,
        'unit': item.unit,
        'quantityOnHand': item.quantityOnHand,
        'reorderLevel': item.reorderLevel,
        'category': item.category ?? '',
        'active': item.active,
        'updatedAtIso': _dateIso(item.updatedAt ?? now),
        if (movementId != null) 'movementId': movementId,
        if (moveType != null) 'moveType': moveType.storage,
        if (moveQuantity != null) 'moveQuantity': moveQuantity,
        if (reason != null) 'reason': reason,
        if (note != null) 'note': note,
        if (userLabel != null) 'userLabel': userLabel,
        if (moveAt != null || movementId != null)
          'moveDateIso': _dateIso(moveAt ?? now),
      });
    } on FirebaseFunctionsException catch (e, st) {
      debugPrint('syncInventoryToSheet: ${e.code} ${e.message}\n$st');
    } catch (e, st) {
      debugPrint('syncInventoryToSheet: $e\n$st');
    }
  }

  /// Trae stock + movimientos del mes desde Google Sheets → Firestore.
  Future<InventoryImportResult> importFromSheet({
    required String businessId,
    String? yearMonth,
  }) async {
    if (!canSync) {
      return const InventoryImportResult(
        ok: false,
        message: 'Sheets no configurado (modo demo).',
      );
    }
    try {
      final callable = _functions.httpsCallable(
        'importInventoryFromSheet',
        options: HttpsCallableOptions(timeout: const Duration(seconds: 120)),
      );
      final resp = await callable.call(<String, dynamic>{
        'businessId': businessId,
        'businessName': _businessName(businessId),
        if (yearMonth != null) 'yearMonth': yearMonth,
      });
      final data = Map<String, dynamic>.from(resp.data as Map? ?? {});
      final stock = Map<String, dynamic>.from(data['stock'] as Map? ?? {});
      final moves = Map<String, dynamic>.from(data['movements'] as Map? ?? {});
      final su = (stock['updated'] as num?)?.toInt() ?? 0;
      final sc = (stock['created'] as num?)?.toInt() ?? 0;
      final mu = (moves['updated'] as num?)?.toInt() ?? 0;
      final mc = (moves['created'] as num?)?.toInt() ?? 0;
      return InventoryImportResult(
        ok: true,
        stockUpdated: su,
        stockCreated: sc,
        movesUpdated: mu,
        movesCreated: mc,
        message: 'Inventario: ${su + sc} productos, ${mu + mc} movimientos.',
      );
    } on FirebaseFunctionsException catch (e, st) {
      debugPrint('importInventoryFromSheet: ${e.code} ${e.message}\n$st');
      return InventoryImportResult(ok: false, message: e.message ?? e.code);
    } catch (e, st) {
      debugPrint('importInventoryFromSheet: $e\n$st');
      return InventoryImportResult(ok: false, message: '$e');
    }
  }
}

class InventoryImportResult {
  const InventoryImportResult({
    required this.ok,
    this.message,
    this.stockUpdated = 0,
    this.stockCreated = 0,
    this.movesUpdated = 0,
    this.movesCreated = 0,
  });

  final bool ok;
  final String? message;
  final int stockUpdated;
  final int stockCreated;
  final int movesUpdated;
  final int movesCreated;
}
