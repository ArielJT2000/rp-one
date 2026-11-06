import 'dart:typed_data';

import 'package:intl/intl.dart';

import '../../inventory/domain/inventory_item.dart';
import '../../receipts/domain/income_entry.dart';
import '../../receipts/domain/receipt_voucher.dart';
import 'simple_xlsx.dart';

enum ExcelExportKind { gastos, ventas, both }

/// Exporta ingresos/gastos/inventario a .xlsx local (misma forma que Sheets).
abstract final class FinanceExcelExporter {
  static const gastosHeaders = [
    'Grupo',
    'Area',
    'Categoria',
    'Proveedor',
    'Producto',
    'Fecha de factura',
    'No. de Factura',
    'Forma de Pago',
    'Valor Exento',
    'Valor Gravado 15%',
    'Valor Gravado 18%',
    'ISV 15%',
    'ISV 18%',
    'Descuento',
    'TOTAL FACTURA',
    'UrlComprobante',
    'Notas',
    'ReceiptId',
  ];

  static const ventasHeaders = [
    'Cliente',
    'Fecha Factura',
    'Número de factura',
    'Descripción de factura',
    'Valor Exento',
    'Valor Gravado 15%',
    'Valor Gravado 18%',
    'ISV 15%',
    'ISV 18%',
    'Descuento',
    'Total',
    'UrlComprobante',
    'Notas',
    'ReceiptId',
  ];

  static const inventoryHeaders = [
    'Negocio',
    'Producto',
    'Unidad',
    'Stock',
    'Minimo',
    'Categoria',
    'Activo',
    'ItemId',
  ];

  static String monthTitle(DateTime month, String suffix) {
    const names = [
      'Enero',
      'Febrero',
      'Marzo',
      'Abril',
      'Mayo',
      'Junio',
      'Julio',
      'Agosto',
      'Septiembre',
      'Octubre',
      'Noviembre',
      'Diciembre',
    ];
    return '${names[month.month - 1]} ${month.year} $suffix';
  }

  static String fileName({
    required DateTime month,
    required String businessLabel,
    required ExcelExportKind kind,
  }) {
    final ym = DateFormat('yyyy-MM').format(month);
    final biz = businessLabel.toLowerCase().replaceAll(
      RegExp(r'[^a-z0-9áéíóúñ]+', caseSensitive: false),
      '_',
    );
    final k = switch (kind) {
      ExcelExportKind.gastos => 'gastos',
      ExcelExportKind.ventas => 'ventas',
      ExcelExportKind.both => 'finanzas',
    };
    return 'rp_one_${biz}_${ym}_$k.xlsx';
  }

  static Uint8List build({
    required List<ReceiptVoucher> expenses,
    required List<IncomeEntry> incomes,
    required DateTime month,
    required ExcelExportKind kind,
    String? businessId,
    List<InventoryItem> inventory = const [],
  }) {
    bool inMonth(DateTime d) => d.year == month.year && d.month == month.month;

    final gastos = expenses.where((e) {
      if (e.isVoided) return false;
      if (businessId != null && e.businessId != businessId) return false;
      return inMonth(e.invoiceDate);
    }).toList()..sort((a, b) => a.invoiceDate.compareTo(b.invoiceDate));

    final ventas = incomes.where((e) {
      if (e.isVoided) return false;
      if (businessId != null && e.businessId != businessId) return false;
      return inMonth(e.invoiceDate);
    }).toList()..sort((a, b) => a.invoiceDate.compareTo(b.invoiceDate));

    final xlsx = SimpleXlsx();
    final dateFmt = DateFormat('yyyy-MM-dd');

    if (kind == ExcelExportKind.gastos || kind == ExcelExportKind.both) {
      final rows = <List<Object?>>[gastosHeaders];
      for (final e in gastos) {
        rows.add([
          'Gastos',
          e.area.labelEs,
          e.category.labelEs,
          e.supplierName,
          e.product,
          dateFmt.format(e.invoiceDate),
          e.invoiceNumber,
          e.paymentMethod.labelEs,
          e.exemptCents / 100.0,
          e.taxed15Cents / 100.0,
          e.taxed18Cents / 100.0,
          e.isv15Cents / 100.0,
          e.isv18Cents / 100.0,
          e.discountCents / 100.0,
          e.totalCents / 100.0,
          e.attachmentUrl ?? '',
          e.notes ?? '',
          e.id,
        ]);
      }
      xlsx.addSheet(monthTitle(month, 'gastos'), rows);
    }

    if (kind == ExcelExportKind.ventas || kind == ExcelExportKind.both) {
      final rows = <List<Object?>>[ventasHeaders];
      for (final e in ventas) {
        rows.add([
          e.cliente,
          dateFmt.format(e.invoiceDate),
          e.invoiceNumber,
          e.description,
          e.exemptCents / 100.0,
          e.taxed15Cents / 100.0,
          e.taxed18Cents / 100.0,
          e.isv15Cents / 100.0,
          e.isv18Cents / 100.0,
          e.discountCents / 100.0,
          e.totalCents / 100.0,
          e.attachmentUrl ?? '',
          e.notes ?? '',
          e.id,
        ]);
      }
      xlsx.addSheet(monthTitle(month, 'ventas'), rows);
    }

    // Inventario siempre cuando hay ítems (stock actual, no filtrado por mes).
    final inv =
        inventory.where((e) {
          if (!e.active) return false;
          if (businessId != null && e.businessId != businessId) return false;
          return InventoryBusinessIds.isSupported(e.businessId);
        }).toList()..sort((a, b) {
          final byBiz = a.businessId.compareTo(b.businessId);
          if (byBiz != 0) return byBiz;
          return a.name.toLowerCase().compareTo(b.name.toLowerCase());
        });

    if (inv.isNotEmpty || kind == ExcelExportKind.both) {
      final rows = <List<Object?>>[inventoryHeaders];
      for (final e in inv) {
        rows.add([
          InventoryBusinessIds.label(e.businessId),
          e.name,
          e.unit,
          e.quantityOnHand,
          e.reorderLevel,
          e.category ?? '',
          e.active ? 'Sí' : 'No',
          e.id,
        ]);
      }
      xlsx.addSheet('Inventario', rows);
    }

    return xlsx.encode();
  }
}
