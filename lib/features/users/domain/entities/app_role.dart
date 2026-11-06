/// Roles del sistema (solo 3).
enum AppRole {
  superAdmin,
  admin,
  cashier;

  String get labelEs {
    switch (this) {
      case AppRole.superAdmin:
        return 'Superadministrador';
      case AppRole.admin:
        return 'Administrador';
      case AppRole.cashier:
        return 'Cajero';
    }
  }

  /// Lee rol desde Firestore. Roles viejos (manager/accountant) → admin.
  static AppRole fromStorage(String value) {
    final v = value.trim().toLowerCase().replaceAll(RegExp(r'[\s_-]+'), '');
    switch (v) {
      case 'superadmin':
      case 'superadministrador':
        return AppRole.superAdmin;
      case 'admin':
      case 'administrador':
      case 'manager':
      case 'accountant':
        return AppRole.admin;
      case 'cashier':
      case 'cajero':
        return AppRole.cashier;
      default:
        return AppRole.cashier;
    }
  }
}

/// Permisos atómicos evaluables en UI.
enum AppPermission {
  manageUsers,
  manageBusinesses,
  viewDashboard,
  createIncome,
  createExpense,
  /// Corregir / anular ingresos y gastos (ventana 30 días).
  editFinanceEntries,
  viewReports,
  /// Totales del panel: solo superAdmin y admin.
  viewFinancialTotals,
  viewReceipts,
  manageAccounts,
  managePayables,
  manageReceivables,
  viewAudit,
  /// Ajustes / configuración: solo superAdmin.
  manageSettings,
  /// Ver catálogo e historial de inventario.
  viewInventory,
  /// Entradas, salidas y alta de productos.
  manageInventory,
  /// Ajuste libre de stock (puede forzar cantidad).
  adjustInventory,
}

/// Matriz rol → permisos.
abstract final class RolePermissions {
  static const Map<AppRole, Set<AppPermission>> matrix = {
    /// Todo + configuración (Ajustes).
    AppRole.superAdmin: {
      AppPermission.manageUsers,
      AppPermission.manageBusinesses,
      AppPermission.viewDashboard,
      AppPermission.createIncome,
      AppPermission.createExpense,
      AppPermission.editFinanceEntries,
      AppPermission.viewReports,
      AppPermission.viewFinancialTotals,
      AppPermission.viewReceipts,
      AppPermission.manageAccounts,
      AppPermission.managePayables,
      AppPermission.manageReceivables,
      AppPermission.viewAudit,
      AppPermission.manageSettings,
      AppPermission.viewInventory,
      AppPermission.manageInventory,
      AppPermission.adjustInventory,
    },
    /// Todo lo operativo (incluye totales y modificar cualquier factura);
    /// sin Ajustes de sistema.
    AppRole.admin: {
      AppPermission.manageUsers,
      AppPermission.manageBusinesses,
      AppPermission.viewDashboard,
      AppPermission.createIncome,
      AppPermission.createExpense,
      AppPermission.editFinanceEntries,
      AppPermission.viewReports,
      AppPermission.viewFinancialTotals,
      AppPermission.viewReceipts,
      AppPermission.manageAccounts,
      AppPermission.managePayables,
      AppPermission.manageReceivables,
      AppPermission.viewAudit,
      AppPermission.viewInventory,
      AppPermission.manageInventory,
      AppPermission.adjustInventory,
    },
    /// Registrar ingreso / gasto y corregir los propios (30 días).
    AppRole.cashier: {
      AppPermission.viewDashboard,
      AppPermission.createIncome,
      AppPermission.createExpense,
      AppPermission.editFinanceEntries,
      AppPermission.viewInventory,
      AppPermission.manageInventory,
    },
  };

  static bool has(AppRole role, AppPermission permission) {
    return matrix[role]?.contains(permission) ?? false;
  }
}
