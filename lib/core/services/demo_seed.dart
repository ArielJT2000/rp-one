import '../../features/businesses/domain/entities/business.dart';
import '../../features/users/domain/entities/app_role.dart';
import '../../features/users/domain/entities/app_user.dart';
import '../constants/app_constants.dart';

/// Datos semilla para modo demo (sin Firebase).
abstract final class DemoSeed {
  static final Company company = Company(
    id: AppConstants.companyDemoId,
    name: 'Grupo Demo HN',
    legalName: 'Grupo Demo Honduras S. de R.L.',
  );

  static final List<Business> businesses = [
    Business(
      id: 'biz_comidas',
      companyId: AppConstants.companyDemoId,
      name: 'Pepsi',
      legalName: 'Inversiones Jesus Roberto y Roberto S de RL',
      rtn: '05019010335701',
      address: 'San Pedro Sula, Cortés',
      phone: '+504 9991-9145',
      email: 'robertoperaza56@yahoo.es',
      type: BusinessType.foodService,
      currencyCode: 'HNL',
      createdAt: DateTime(2024, 1, 15),
      updatedAt: DateTime(2024, 1, 15),
    ),
    Business(
      id: 'biz_tortilleria',
      companyId: AppConstants.companyDemoId,
      name: 'Tortillería',
      legalName: 'Inversiones JARGU',
      rtn: '05019025293086',
      address:
          'Residencial El Barrial 2 y 3 Calle, 9 Ave. N.O. Bloque #10, '
          'atrás de Unitec, San Pedro Sula, Cortés',
      phone: '9991-9145',
      email: 'robertoperaza56@yahoo.es',
      type: BusinessType.tortilleria,
      currencyCode: 'HNL',
      createdAt: DateTime(2024, 2, 1),
      updatedAt: DateTime(2024, 2, 1),
    ),
    Business(
      id: 'biz_sigua',
      companyId: AppConstants.companyDemoId,
      name: 'Sigua',
      legalName: 'Inversiones Jesus Roberto y Roberto S de RL',
      rtn: '05019010335701',
      address: 'San Pedro Sula, Cortés',
      phone: '+504 9991-9145',
      email: 'robertoperaza56@yahoo.es',
      type: BusinessType.sigua,
      currencyCode: 'HNL',
      createdAt: DateTime(2024, 3, 1),
      updatedAt: DateTime(2024, 3, 1),
    ),
  ];

  static final AppUser admin = AppUser(
    uid: 'demo_super_uid',
    email: AppConstants.demoEmail,
    displayName: 'Super Admin Demo',
    role: AppRole.superAdmin,
    companyId: AppConstants.companyDemoId,
    businessIds: businesses.map((b) => b.id).toList(),
  );

  static final List<AppUser> users = [
    admin,
    AppUser(
      uid: 'demo_admin_ops_uid',
      email: 'admin.ops@demo.local',
      displayName: 'Admin Demo',
      role: AppRole.admin,
      companyId: AppConstants.companyDemoId,
      businessIds: businesses.map((b) => b.id).toList(),
    ),
    AppUser(
      uid: 'demo_cajero_uid',
      email: 'cajero@demo.local',
      displayName: 'Cajero Demo',
      role: AppRole.cashier,
      companyId: AppConstants.companyDemoId,
      businessIds: const ['biz_comidas'],
    ),
  ];
}
