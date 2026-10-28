import 'package:flutter_test/flutter_test.dart';
import 'package:sistema_financiero/features/receipts/domain/expense_area.dart';
import 'package:sistema_financiero/features/receipts/domain/receipt_category.dart';
import 'package:sistema_financiero/features/receipts/domain/receipt_voucher.dart';
import 'package:sistema_financiero/features/users/domain/entities/app_role.dart';

void main() {
  test('computeTotalCents replica Excel (exento + gravado + ISV − desc)', () {
    // Gravado 15% = 1000 → ISV 150; total = 500 + 1000 + 150 = 1650
    final total = ReceiptVoucher.computeTotalCents(
      exemptCents: 50000,
      taxed15Cents: 100000,
      taxed18Cents: 0,
      discountCents: 0,
    );
    expect(total, 165000);
  });

  test('admin y superAdmin pueden ver comprobantes', () {
    expect(
      RolePermissions.has(AppRole.superAdmin, AppPermission.viewReceipts),
      isTrue,
    );
    expect(
      RolePermissions.has(AppRole.admin, AppPermission.viewReceipts),
      isTrue,
    );
    expect(
      RolePermissions.has(AppRole.cashier, AppPermission.viewReceipts),
      isFalse,
    );
  });

  test('voucher guarda área y forma de pago del Excel', () {
    final voucher = ReceiptVoucher(
      id: '1',
      businessId: 'biz_tortilleria',
      businessName: 'Tortillería',
      supplierName: 'TEXACO',
      invoiceNumber: '000-001',
      invoiceDate: DateTime(2026, 9, 9),
      area: ExpenseArea.produccion,
      category: ReceiptCategory.combustible,
      paymentMethod: PaymentMethod.efectivo,
      product: 'combustible Felipe',
      exemptCents: 181110,
      taxed15Cents: 0,
      taxed18Cents: 0,
      discountCents: 0,
      totalCents: 181110,
      attachmentLabel: 't.jpg',
      createdAt: DateTime(2026, 9, 9),
    );
    expect(voucher.area.labelEs, 'Producción');
    expect(voucher.paymentMethod.labelEs, 'Efectivo');
    expect(voucher.category.labelEs, 'Combustible');
  });
}
