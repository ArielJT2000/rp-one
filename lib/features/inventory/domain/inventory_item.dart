import 'package:equatable/equatable.dart';

enum InventoryMoveType {
  inbound,
  outbound,
  adjust;

  String get storage {
    switch (this) {
      case InventoryMoveType.inbound:
        return 'in';
      case InventoryMoveType.outbound:
        return 'out';
      case InventoryMoveType.adjust:
        return 'adjust';
    }
  }

  String get labelEs {
    switch (this) {
      case InventoryMoveType.inbound:
        return 'Entrada';
      case InventoryMoveType.outbound:
        return 'Salida';
      case InventoryMoveType.adjust:
        return 'Ajuste';
    }
  }

  static InventoryMoveType fromStorage(String value) {
    switch (value) {
      case 'in':
        return InventoryMoveType.inbound;
      case 'out':
        return InventoryMoveType.outbound;
      case 'adjust':
        return InventoryMoveType.adjust;
      default:
        return InventoryMoveType.inbound;
    }
  }
}

/// Motivos frecuentes de movimiento.
abstract final class InventoryReasons {
  static const purchase = 'Compra';
  static const production = 'Producción';
  static const kitchenUse = 'Uso cocina';
  static const waste = 'Merma';
  static const other = 'Otro';
  static const adjust = 'Ajuste de inventario';

  static List<String> forType(
    InventoryMoveType type, {
    required bool tortilleria,
  }) {
    switch (type) {
      case InventoryMoveType.inbound:
        return [purchase, production, other];
      case InventoryMoveType.outbound:
        return [
          if (tortilleria) 'Consumo de producción' else kitchenUse,
          waste,
          other,
        ];
      case InventoryMoveType.adjust:
        return [adjust, other];
    }
  }
}

class InventoryItem extends Equatable {
  const InventoryItem({
    required this.id,
    required this.businessId,
    required this.name,
    required this.unit,
    required this.quantityOnHand,
    this.sku,
    this.category,
    this.reorderLevel = 0,
    this.active = true,
    this.updatedAt,
    this.createdAt,
  });

  final String id;
  final String businessId;
  final String name;
  final String unit;
  final double quantityOnHand;
  final String? sku;
  final String? category;
  final double reorderLevel;
  final bool active;
  final DateTime? updatedAt;
  final DateTime? createdAt;

  bool get isLowStock =>
      active && reorderLevel > 0 && quantityOnHand <= reorderLevel;

  InventoryItem copyWith({
    String? name,
    String? unit,
    double? quantityOnHand,
    String? sku,
    String? category,
    double? reorderLevel,
    bool? active,
    DateTime? updatedAt,
  }) {
    return InventoryItem(
      id: id,
      businessId: businessId,
      name: name ?? this.name,
      unit: unit ?? this.unit,
      quantityOnHand: quantityOnHand ?? this.quantityOnHand,
      sku: sku ?? this.sku,
      category: category ?? this.category,
      reorderLevel: reorderLevel ?? this.reorderLevel,
      active: active ?? this.active,
      updatedAt: updatedAt ?? this.updatedAt,
      createdAt: createdAt,
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'businessId': businessId,
    'name': name,
    'unit': unit,
    'quantityOnHand': quantityOnHand,
    'sku': sku,
    'category': category,
    'reorderLevel': reorderLevel,
    'active': active,
    'updatedAt': updatedAt?.toIso8601String(),
    'createdAt': createdAt?.toIso8601String(),
  };

  factory InventoryItem.fromMap(Map<String, dynamic> map, {String? id}) {
    return InventoryItem(
      id: id ?? map['id'] as String? ?? '',
      businessId: map['businessId'] as String? ?? '',
      name: map['name'] as String? ?? '',
      unit: map['unit'] as String? ?? 'und',
      quantityOnHand: (map['quantityOnHand'] as num?)?.toDouble() ?? 0,
      sku: map['sku'] as String?,
      category: map['category'] as String?,
      reorderLevel: (map['reorderLevel'] as num?)?.toDouble() ?? 0,
      active: map['active'] as bool? ?? true,
      updatedAt: map['updatedAt'] != null
          ? DateTime.tryParse(map['updatedAt'].toString())
          : null,
      createdAt: map['createdAt'] != null
          ? DateTime.tryParse(map['createdAt'].toString())
          : null,
    );
  }

  @override
  List<Object?> get props => [
    id,
    businessId,
    name,
    unit,
    quantityOnHand,
    sku,
    category,
    reorderLevel,
    active,
  ];
}

class InventoryMovement extends Equatable {
  const InventoryMovement({
    required this.id,
    required this.itemId,
    required this.businessId,
    required this.type,
    required this.quantity,
    required this.reason,
    required this.createdByUid,
    required this.createdAt,
    this.note,
    this.createdByName,
    this.resultingQty,
    this.productName,
    this.unit,
  });

  final String id;
  final String itemId;
  final String businessId;
  final InventoryMoveType type;
  final double quantity;
  final String reason;
  final String? note;
  final String createdByUid;
  final String? createdByName;
  final DateTime createdAt;

  /// Stock resultante tras el movimiento (Sheet / ajustes).
  final double? resultingQty;

  /// Denormalizado desde Sheets para la tabla.
  final String? productName;
  final String? unit;

  Map<String, dynamic> toMap() => {
    'id': id,
    'itemId': itemId,
    'businessId': businessId,
    'type': type.storage,
    'quantity': quantity,
    'reason': reason,
    'note': note,
    'createdByUid': createdByUid,
    'createdByName': createdByName,
    'createdAt': createdAt.toIso8601String(),
    if (resultingQty != null) 'resultingQty': resultingQty,
    if (productName != null) 'productName': productName,
    if (unit != null) 'unit': unit,
  };

  static DateTime _parseDate(dynamic raw) {
    if (raw == null) return DateTime.now();
    if (raw is DateTime) return raw;
    try {
      // cloud_firestore Timestamp
      final dynamic toDate = (raw as dynamic).toDate;
      if (toDate is Function) {
        final d = toDate() as DateTime;
        return d;
      }
    } catch (_) {}
    return DateTime.tryParse(raw.toString()) ?? DateTime.now();
  }

  factory InventoryMovement.fromMap(Map<String, dynamic> map, {String? id}) {
    return InventoryMovement(
      id: id ?? map['id'] as String? ?? '',
      itemId: map['itemId'] as String? ?? '',
      businessId: map['businessId'] as String? ?? '',
      type: InventoryMoveType.fromStorage(map['type'] as String? ?? 'in'),
      quantity: (map['quantity'] as num?)?.toDouble() ?? 0,
      reason: map['reason'] as String? ?? '',
      note: map['note'] as String?,
      createdByUid: map['createdByUid'] as String? ?? '',
      createdByName: map['createdByName'] as String?,
      createdAt: _parseDate(map['createdAt']),
      resultingQty: (map['resultingQty'] as num?)?.toDouble(),
      productName: map['productName'] as String?,
      unit: map['unit'] as String?,
    );
  }

  @override
  List<Object?> get props => [id, itemId, type, quantity, reason, createdAt];
}

/// Negocios con inventario en esta fase.
abstract final class InventoryBusinessIds {
  static const pepsi = 'biz_comidas';
  static const tortilleria = 'biz_tortilleria';

  static const supported = [pepsi, tortilleria];

  static bool isSupported(String businessId) => supported.contains(businessId);

  static String label(String businessId) {
    switch (businessId) {
      case pepsi:
        return 'Pepsi';
      case tortilleria:
        return 'Tortillería';
      default:
        return businessId;
    }
  }

  static bool isTortilleria(String businessId) => businessId == tortilleria;
}
