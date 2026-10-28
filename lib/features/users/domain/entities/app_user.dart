import 'package:equatable/equatable.dart';

import 'app_role.dart';

/// Usuario de la aplicación (perfil + rol).
class AppUser extends Equatable {
  const AppUser({
    required this.uid,
    required this.email,
    required this.displayName,
    required this.role,
    required this.companyId,
    this.businessIds = const [],
    this.active = true,
  });

  final String uid;
  final String email;
  final String displayName;
  final AppRole role;
  final String companyId;
  final List<String> businessIds;
  final bool active;

  bool can(AppPermission permission) => RolePermissions.has(role, permission);

  AppUser copyWith({
    String? displayName,
    AppRole? role,
    List<String>? businessIds,
    bool? active,
  }) {
    return AppUser(
      uid: uid,
      email: email,
      displayName: displayName ?? this.displayName,
      role: role ?? this.role,
      companyId: companyId,
      businessIds: businessIds ?? this.businessIds,
      active: active ?? this.active,
    );
  }

  Map<String, dynamic> toMap() => {
        'uid': uid,
        'email': email,
        'displayName': displayName,
        'role': role.name,
        'companyId': companyId,
        'businessIds': businessIds,
        'active': active,
      };

  factory AppUser.fromMap(Map<String, dynamic> map) {
    return AppUser(
      uid: map['uid'] as String? ?? '',
      email: map['email'] as String? ?? '',
      displayName: map['displayName'] as String? ?? '',
      role: AppRole.fromStorage(map['role'] as String? ?? 'cashier'),
      companyId: map['companyId'] as String? ?? '',
      businessIds: (map['businessIds'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      active: map['active'] as bool? ?? true,
    );
  }

  @override
  List<Object?> get props =>
      [uid, email, displayName, role, companyId, businessIds, active];
}
