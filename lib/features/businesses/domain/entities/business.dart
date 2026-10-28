import 'package:equatable/equatable.dart';

/// Tipo de negocio soportado (extensible).
enum BusinessType {
  foodService,
  tortilleria,
  sigua,
  other;

  String get labelEs {
    switch (this) {
      case BusinessType.foodService:
        return 'Pepsi';
      case BusinessType.tortilleria:
        return 'Tortillería';
      case BusinessType.sigua:
        return 'Sigua';
      case BusinessType.other:
        return 'Otro';
    }
  }

  static BusinessType fromStorage(String value) {
    return BusinessType.values.firstWhere(
      (t) => t.name == value,
      orElse: () => BusinessType.other,
    );
  }
}

/// Negocio / unidad operativa dentro de una compañía.
class Business extends Equatable {
  const Business({
    required this.id,
    required this.companyId,
    required this.name,
    required this.legalName,
    required this.rtn,
    required this.address,
    required this.phone,
    required this.email,
    required this.type,
    required this.currencyCode,
    this.logoUrl,
    this.active = true,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String companyId;
  final String name;
  final String legalName;
  final String rtn;
  final String address;
  final String phone;
  final String email;
  final BusinessType type;
  final String currencyCode;
  final String? logoUrl;
  final bool active;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  Map<String, dynamic> toMap() => {
        'id': id,
        'companyId': companyId,
        'name': name,
        'legalName': legalName,
        'rtn': rtn,
        'address': address,
        'phone': phone,
        'email': email,
        'type': type.name,
        'currencyCode': currencyCode,
        'logoUrl': logoUrl,
        'active': active,
        'createdAt': createdAt?.toIso8601String(),
        'updatedAt': updatedAt?.toIso8601String(),
      };

  factory Business.fromMap(Map<String, dynamic> map) {
    return Business(
      id: map['id'] as String? ?? '',
      companyId: map['companyId'] as String? ?? '',
      name: map['name'] as String? ?? '',
      legalName: map['legalName'] as String? ?? '',
      rtn: map['rtn'] as String? ?? '',
      address: map['address'] as String? ?? '',
      phone: map['phone'] as String? ?? '',
      email: map['email'] as String? ?? '',
      type: BusinessType.fromStorage(map['type'] as String? ?? 'other'),
      currencyCode: map['currencyCode'] as String? ?? 'HNL',
      logoUrl: map['logoUrl'] as String?,
      active: map['active'] as bool? ?? true,
      createdAt: map['createdAt'] != null
          ? DateTime.tryParse(map['createdAt'].toString())
          : null,
      updatedAt: map['updatedAt'] != null
          ? DateTime.tryParse(map['updatedAt'].toString())
          : null,
    );
  }

  @override
  List<Object?> get props => [
        id,
        companyId,
        name,
        legalName,
        rtn,
        address,
        phone,
        email,
        type,
        currencyCode,
        logoUrl,
        active,
      ];
}

/// Compañía contenedora multiempresa.
class Company extends Equatable {
  const Company({
    required this.id,
    required this.name,
    required this.legalName,
    this.active = true,
  });

  final String id;
  final String name;
  final String legalName;
  final bool active;

  @override
  List<Object?> get props => [id, name, legalName, active];
}

/// Selección de alcance: todos los negocios o uno concreto.
sealed class BusinessScope {
  const BusinessScope();
}

class AllBusinessesScope extends BusinessScope {
  const AllBusinessesScope();
}

class SingleBusinessScope extends BusinessScope {
  const SingleBusinessScope(this.businessId);
  final String businessId;
}
