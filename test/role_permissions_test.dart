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
      expect(
        RolePermissions.has(AppRole.cashier, AppPermission.editFinanceEntries),
        isTrue,
      );
      expect(
        RolePermissions.has(AppRole.cashier, AppPermission.viewInventory),
        isTrue,
      );
      expect(
        RolePermissions.has(AppRole.cashier, AppPermission.manageInventory),
        isTrue,
      );
      expect(
        RolePermissions.has(AppRole.cashier, AppPermission.adjustInventory),
        isFalse,
      );
    });

    test('admin ve totales y puede modificar, sin ajustes de sistema', () {
      expect(
        RolePermissions.has(AppRole.admin, AppPermission.viewFinancialTotals),
        isTrue,
      );
      expect(
        RolePermissions.has(AppRole.admin, AppPermission.editFinanceEntries),
        isTrue,
      );
      expect(
        RolePermissions.has(AppRole.admin, AppPermission.manageSettings),
        isFalse,
      );
    });
  });
}
