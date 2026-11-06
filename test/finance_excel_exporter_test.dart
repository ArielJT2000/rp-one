import 'package:flutter_test/flutter_test.dart';
import 'package:sistema_financiero/features/exports/data/finance_excel_exporter.dart';
import 'package:sistema_financiero/features/receipts/domain/expense_area.dart';
import 'package:sistema_financiero/features/receipts/domain/income_entry.dart';
import 'package:sistema_financiero/features/receipts/domain/receipt_category.dart';
import 'package:sistema_financiero/features/receipts/domain/receipt_voucher.dart';

void main() {
  test('build genera xlsx no vacío con gastos y ventas del mes', () {
    final month = DateTime(2026, 11, 1);
    final expense = ReceiptVoucher(
      id: 'exp1',
      businessId: 'biz_comidas',
      businessName: 'Pepsi',
      supplierName: 'Proveedor',
      invoiceNumber: 'F-1',
      invoiceDate: DateTime(2026, 11, 5),
      area: ExpenseArea.produccion,
      category: ReceiptCategory.materiaPrima,
      paymentMethod: PaymentMethod.efectivo,
      product: 'Pollo',
      exemptCents: 0,
      taxed15Cents: 10000,
      taxed18Cents: 0,
      discountCents: 0,
      totalCents: 11500,
      attachmentLabel: 'foto',
      createdAt: DateTime(2026, 11, 5),
    );
    final income = IncomeEntry(
      id: 'inc1',
      businessId: 'biz_comidas',
      businessName: 'Pepsi',
      cliente: 'Cliente',
      invoiceNumber: 'V-1',
      invoiceDate: DateTime(2026, 11, 6),
      description: 'Venta',
      exemptCents: 5000,
      taxed15Cents: 0,
      taxed18Cents: 0,
      discountCents: 0,
      totalCents: 5000,
      isPendingCollection: false,
      createdAt: DateTime(2026, 11, 6),
    );

    final bytes = FinanceExcelExporter.build(
      expenses: [expense],
      incomes: [income],
      inventory: const [],
      month: month,
      kind: ExcelExportKind.both,
      businessId: 'biz_comidas',
    );

    expect(bytes.length, greaterThan(100));
    // Firma ZIP de un xlsx
    expect(bytes[0], 0x50); // P
    expect(bytes[1], 0x4B); // K
  });
}
