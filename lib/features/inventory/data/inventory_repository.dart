import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/services/firebase_bootstrap.dart';
import '../domain/inventory_item.dart';

/// Inventario por negocio: items + movimientos con stock atómico.
class InventoryRepository {
  InventoryRepository({FirebaseFirestore? firestore}) : _firestore = firestore;

  final FirebaseFirestore? _firestore;
  final _uuid = const Uuid();

  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;

  /// Caché local (modo demo / offline de desarrollo).
  final Map<String, List<InventoryItem>> _localItems = {};
  final Map<String, List<InventoryMovement>> _localMoves = {};
  final Map<String, StreamController<List<InventoryItem>>> _localItemCtrls = {};
  final Map<String, StreamController<List<InventoryMovement>>> _localMoveCtrls =
      {};

  bool get isCloud {
    final b = FirebaseBootstrap.current;
    return b.isConfigured && !b.demoMode;
  }

  CollectionReference<Map<String, dynamic>> _items(
    String companyId,
    String businessId,
  ) => _db
      .collection('companies')
      .doc(companyId)
      .collection('businesses')
      .doc(businessId)
      .collection('inventory_items');

  CollectionReference<Map<String, dynamic>> _moves(
    String companyId,
    String businessId,
  ) => _db
      .collection('companies')
      .doc(companyId)
      .collection('businesses')
      .doc(businessId)
      .collection('inventory_movements');

  Stream<List<InventoryItem>> watchItems({
    required String companyId,
    required String businessId,
  }) {
    if (!isCloud) {
      _ensureLocalSeed(businessId);
      final ctrl = _localItemCtrls.putIfAbsent(
        businessId,
        () => StreamController<List<InventoryItem>>.broadcast(),
      );
      return Stream.multi((listener) {
        listener.add(_snapshotItems(businessId));
        final sub = ctrl.stream.listen(
          listener.add,
          onError: listener.addError,
          onDone: listener.close,
        );
        listener.onCancel = sub.cancel;
      });
    }

    return _items(
      companyId,
      businessId,
    ).where('active', isEqualTo: true).snapshots().map((snap) {
      final list = [
        for (final doc in snap.docs)
          InventoryItem.fromMap({
            ...doc.data(),
            'businessId': businessId,
          }, id: doc.id),
      ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      return list;
    });
  }

  Stream<List<InventoryMovement>> watchMovements({
    required String companyId,
    required String businessId,
    required String itemId,
    int limit = 40,
  }) {
    if (!isCloud) {
      final key = '$businessId|$itemId';
      final ctrl = _localMoveCtrls.putIfAbsent(
        key,
        () => StreamController<List<InventoryMovement>>.broadcast(),
      );
      return Stream.multi((listener) {
        listener.add(_snapshotMoves(businessId, itemId, limit));
        final sub = ctrl.stream.listen(
          listener.add,
          onError: listener.addError,
          onDone: listener.close,
        );
        listener.onCancel = sub.cancel;
      });
    }

    return _moves(companyId, businessId)
        .where('itemId', isEqualTo: itemId)
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .snapshots()
        .map((snap) {
          return [
            for (final doc in snap.docs)
              InventoryMovement.fromMap({
                ...doc.data(),
                'businessId': businessId,
              }, id: doc.id),
          ];
        });
  }

  /// Todos los movimientos del negocio (tabla Entradas/Salidas).
  Stream<List<InventoryMovement>> watchAllMovements({
    required String companyId,
    required String businessId,
    int limit = 200,
  }) {
    if (!isCloud) {
      final ctrl = _localMoveCtrls.putIfAbsent(
        '$businessId|*',
        () => StreamController<List<InventoryMovement>>.broadcast(),
      );
      return Stream.multi((listener) {
        final all = [...?_localMoves[businessId]]
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
        listener.add(all.take(limit).toList());
        final sub = ctrl.stream.listen(
          listener.add,
          onError: listener.addError,
          onDone: listener.close,
        );
        listener.onCancel = sub.cancel;
      });
    }

    return _moves(companyId, businessId)
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .snapshots()
        .map((snap) {
          return [
            for (final doc in snap.docs)
              InventoryMovement.fromMap({
                ...doc.data(),
                'businessId': businessId,
              }, id: doc.id),
          ];
        });
  }

  Future<InventoryItem> createItem({
    required String companyId,
    required String businessId,
    required String name,
    required String unit,
    double quantityOnHand = 0,
    double reorderLevel = 0,
    String? category,
  }) async {
    final id = _uuid.v4();
    final now = DateTime.now();
    final item = InventoryItem(
      id: id,
      businessId: businessId,
      name: name.trim(),
      unit: unit.trim().isEmpty ? 'und' : unit.trim(),
      quantityOnHand: quantityOnHand < 0 ? 0 : quantityOnHand,
      reorderLevel: reorderLevel < 0 ? 0 : reorderLevel,
      category: category?.trim().isEmpty == true ? null : category?.trim(),
      active: true,
      createdAt: now,
      updatedAt: now,
    );

    if (!isCloud) {
      _ensureLocalSeed(businessId);
      _localItems[businessId] = [...?_localItems[businessId], item];
      _emitItems(businessId);
      return item;
    }

    await _items(companyId, businessId).doc(id).set({
      ...item.toMap(),
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    return item;
  }

  Future<void> updateItemMeta({
    required String companyId,
    required String businessId,
    required String itemId,
    String? name,
    String? unit,
    double? reorderLevel,
    bool? active,
  }) async {
    if (!isCloud) {
      final list = _localItems[businessId] ?? [];
      final i = list.indexWhere((e) => e.id == itemId);
      if (i < 0) return;
      list[i] = list[i].copyWith(
        name: name,
        unit: unit,
        reorderLevel: reorderLevel,
        active: active,
        updatedAt: DateTime.now(),
      );
      _localItems[businessId] = list;
      _emitItems(businessId);
      return;
    }

    final patch = <String, dynamic>{'updatedAt': FieldValue.serverTimestamp()};
    if (name != null) patch['name'] = name.trim();
    if (unit != null) patch['unit'] = unit.trim();
    if (reorderLevel != null) patch['reorderLevel'] = reorderLevel;
    if (active != null) patch['active'] = active;
    await _items(companyId, businessId).doc(itemId).update(patch);
  }

  /// Registra movimiento y actualiza stock en una transacción.
  Future<({InventoryItem item, String movementId, double moveQuantity})>
  applyMovement({
    required String companyId,
    required String businessId,
    required String itemId,
    required InventoryMoveType type,
    required double quantity,
    required String reason,
    required String createdByUid,
    String? createdByName,
    String? note,
    bool allowNegative = false,
  }) async {
    if (quantity <= 0) {
      throw StateError('La cantidad debe ser mayor que cero.');
    }

    if (!isCloud) {
      return _applyLocal(
        businessId: businessId,
        itemId: itemId,
        type: type,
        quantity: quantity,
        reason: reason,
        createdByUid: createdByUid,
        createdByName: createdByName,
        note: note,
        allowNegative: allowNegative,
      );
    }

    final itemRef = _items(companyId, businessId).doc(itemId);
    final moveRef = _moves(companyId, businessId).doc();

    return _db.runTransaction((tx) async {
      final snap = await tx.get(itemRef);
      if (!snap.exists) {
        throw StateError('Producto no encontrado.');
      }
      final current = InventoryItem.fromMap({
        ...snap.data()!,
        'businessId': businessId,
      }, id: snap.id);
      final nextQty = switch (type) {
        InventoryMoveType.inbound => current.quantityOnHand + quantity,
        InventoryMoveType.outbound => current.quantityOnHand - quantity,
        InventoryMoveType.adjust => quantity, // stock absoluto
      };
      if (!allowNegative && type == InventoryMoveType.outbound && nextQty < 0) {
        throw StateError(
          'Stock insuficiente (${_fmt(current.quantityOnHand)} ${current.unit}).',
        );
      }
      if (type == InventoryMoveType.adjust && nextQty < 0) {
        throw StateError('El stock no puede ser negativo.');
      }

      final moveQty = type == InventoryMoveType.adjust
          ? (nextQty - current.quantityOnHand).abs()
          : quantity;
      if (type == InventoryMoveType.adjust && moveQty == 0) {
        throw StateError('El ajuste no cambia el stock.');
      }

      final storedQty = type == InventoryMoveType.adjust ? moveQty : quantity;

      tx.update(itemRef, {
        'quantityOnHand': nextQty,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      tx.set(moveRef, {
        'id': moveRef.id,
        'itemId': itemId,
        'businessId': businessId,
        'type': type.storage,
        'quantity': storedQty,
        'reason': reason,
        if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
        'createdByUid': createdByUid,
        if (createdByName != null) 'createdByName': createdByName,
        'createdAt': FieldValue.serverTimestamp(),
        if (type == InventoryMoveType.adjust) 'resultingQty': nextQty,
      });

      return (
        item: current.copyWith(
          quantityOnHand: nextQty,
          updatedAt: DateTime.now(),
        ),
        movementId: moveRef.id,
        moveQuantity: storedQty,
      );
    });
  }

  /// Semilla Tortillería (idempotente).
  Future<void> ensureTortilleriaSeed(String companyId) async {
    const businessId = InventoryBusinessIds.tortilleria;
    final seeds = [
      ('Maseca', 'lb', 0.0, 10.0),
      ('Agua', 'L', 0.0, 20.0),
      ('Bolsas', 'und', 0.0, 50.0),
    ];

    if (!isCloud) {
      _ensureLocalSeed(businessId);
      return;
    }

    try {
      final existing = await _items(companyId, businessId).limit(1).get();
      if (existing.docs.isNotEmpty) return;
      for (final (name, unit, qty, reorder) in seeds) {
        await createItem(
          companyId: companyId,
          businessId: businessId,
          name: name,
          unit: unit,
          quantityOnHand: qty,
          reorderLevel: reorder,
          category: 'Insumos',
        );
      }
    } catch (e, st) {
      debugPrint('ensureTortilleriaSeed: $e\n$st');
    }
  }

  ({InventoryItem item, String movementId, double moveQuantity}) _applyLocal({
    required String businessId,
    required String itemId,
    required InventoryMoveType type,
    required double quantity,
    required String reason,
    required String createdByUid,
    String? createdByName,
    String? note,
    required bool allowNegative,
  }) {
    _ensureLocalSeed(businessId);
    final list = _localItems[businessId]!;
    final i = list.indexWhere((e) => e.id == itemId);
    if (i < 0) throw StateError('Producto no encontrado.');
    final current = list[i];
    final nextQty = switch (type) {
      InventoryMoveType.inbound => current.quantityOnHand + quantity,
      InventoryMoveType.outbound => current.quantityOnHand - quantity,
      InventoryMoveType.adjust => quantity,
    };
    if (!allowNegative && type == InventoryMoveType.outbound && nextQty < 0) {
      throw StateError(
        'Stock insuficiente (${_fmt(current.quantityOnHand)} ${current.unit}).',
      );
    }
    final moveQty = type == InventoryMoveType.adjust
        ? (nextQty - current.quantityOnHand).abs()
        : quantity;
    final updated = current.copyWith(
      quantityOnHand: nextQty,
      updatedAt: DateTime.now(),
    );
    list[i] = updated;
    final move = InventoryMovement(
      id: _uuid.v4(),
      itemId: itemId,
      businessId: businessId,
      type: type,
      quantity: moveQty,
      reason: reason,
      note: note,
      createdByUid: createdByUid,
      createdByName: createdByName,
      createdAt: DateTime.now(),
    );
    _localMoves[businessId] = [...?_localMoves[businessId], move];
    _emitItems(businessId);
    _emitMoves(businessId, itemId);
    return (item: updated, movementId: move.id, moveQuantity: moveQty);
  }

  List<InventoryItem> _snapshotItems(String businessId) {
    return List.unmodifiable(
      (_localItems[businessId] ?? const []).where((e) => e.active).toList()
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase())),
    );
  }

  List<InventoryMovement> _snapshotMoves(
    String businessId,
    String itemId,
    int limit,
  ) {
    final list =
        (_localMoves[businessId] ?? const [])
            .where((m) => m.itemId == itemId)
            .toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list.take(limit).toList();
  }

  void _emitItems(String businessId) {
    _localItemCtrls[businessId]?.add(_snapshotItems(businessId));
  }

  void _emitMoves(String businessId, String itemId) {
    final key = '$businessId|$itemId';
    _localMoveCtrls[key]?.add(_snapshotMoves(businessId, itemId, 40));
  }

  void _ensureLocalSeed(String businessId) {
    if (_localItems.containsKey(businessId)) return;
    if (businessId == InventoryBusinessIds.tortilleria) {
      final now = DateTime.now();
      _localItems[businessId] = [
        InventoryItem(
          id: 'local_maseca',
          businessId: businessId,
          name: 'Maseca',
          unit: 'lb',
          quantityOnHand: 0,
          reorderLevel: 10,
          category: 'Insumos',
          createdAt: now,
          updatedAt: now,
        ),
        InventoryItem(
          id: 'local_agua',
          businessId: businessId,
          name: 'Agua',
          unit: 'L',
          quantityOnHand: 0,
          reorderLevel: 20,
          category: 'Insumos',
          createdAt: now,
          updatedAt: now,
        ),
        InventoryItem(
          id: 'local_bolsas',
          businessId: businessId,
          name: 'Bolsas',
          unit: 'und',
          quantityOnHand: 0,
          reorderLevel: 50,
          category: 'Insumos',
          createdAt: now,
          updatedAt: now,
        ),
      ];
    } else {
      _localItems[businessId] = [];
    }
    _localMoves[businessId] = [];
  }

  static String _fmt(double n) {
    if (n == n.roundToDouble()) return n.toInt().toString();
    return n.toStringAsFixed(2);
  }

  static String companyIdOrDemo() => AppConstants.companyDemoId;
}
