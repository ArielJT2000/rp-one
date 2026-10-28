import 'package:flutter_test/flutter_test.dart';
import 'package:sistema_financiero/features/users/domain/entities/app_role.dart';

void main() {
  group('RolePermissions', () {
    test('superAdmin tiene todos los permisos listados', () {
      for (final permission in AppPermission.values) {
        expect(RolePermissions.has(AppRole.superAdmin, permission), isTrue);
      }
    });

    test('cajero no gestiona usuarios ni auditoría', () {
      expect(
        RolePermissions.has(AppRole.cashier, AppPermission.manageUsers),
        isFalse,
      );
      expect(
        RolePermissions.has(AppRole.cashier, AppPermission.viewAudit),
        isFalse,
      );
      expect(
        RolePermissions.has(AppRole.cashier, AppPermission.createIncome),
        isTrue,
      );
    });

    test('contador ve reportes y auditoría, no crea ingresos', () {
      expect(
        RolePermissions.has(AppRole.accountant, AppPermission.viewReports),
        isTrue,
      );
      expect(
        RolePermissions.has(AppRole.accountant, AppPermission.viewAudit),
        isTrue,
      );
      expect(
        RolePermissions.has(AppRole.accountant, AppPermission.createIncome),
        isFalse,
      );
    });
  });
}
