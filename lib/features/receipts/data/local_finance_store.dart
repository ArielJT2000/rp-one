import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/expense_area.dart';
import '../domain/income_entry.dart';
import '../domain/receipt_category.dart';
import '../domain/receipt_voucher.dart';

/// Persistencia local de gastos e ingresos (sobrevive al cerrar la app).
///
/// No guarda `attachmentBytes` (muy pesados); sí conserva URLs y metadatos.
class LocalFinanceStore {
  LocalFinanceStore._();

  static const _receiptsKey = 'rp_one_receipts_v1';
  static const _incomesKey = 'rp_one_incomes_v1';

  static SharedPreferences? _prefs;

  static Future<void> init() async {
    _prefs ??= await SharedPreferences.getInstance();
  }

  static SharedPreferences get _p {
    final prefs = _prefs;
    if (prefs == null) {
      throw StateError('LocalFinanceStore.init() no se llamó en main().');
    }
    return prefs;
  }

  static List<ReceiptVoucher> loadReceipts() {
    final raw = _p.getString(_receiptsKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return [
        for (final item in list)
          if (item is Map<String, dynamic>)
            _receiptFromJson(item)
          else if (item is Map)
            _receiptFromJson(Map<String, dynamic>.from(item)),
      ];
    } catch (_) {
      return const [];
    }
  }

  static List<IncomeEntry> loadIncomes() {
    final raw = _p.getString(_incomesKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return [
        for (final item in list)
          if (item is Map<String, dynamic>)
            _incomeFromJson(item)
          else if (item is Map)
            _incomeFromJson(Map<String, dynamic>.from(item)),
      ];
    } catch (_) {
      return const [];
    }
  }

  static Future<void> saveReceipts(List<ReceiptVoucher> receipts) async {
    final encoded = jsonEncode([
      for (final r in receipts) receiptToJson(r),
    ]);
    await _p.setString(_receiptsKey, encoded);
  }

  static Future<void> saveIncomes(List<IncomeEntry> incomes) async {
    final encoded = jsonEncode([
      for (final i in incomes) incomeToJson(i),
    ]);
    await _p.setString(_incomesKey, encoded);
  }

  /// Serialización compartida (local + nube). Sin `attachmentBytes`.
  static Map<String, dynamic> receiptToJson(ReceiptVoucher r) =>
      _receiptToJson(r);

  static ReceiptVoucher receiptFromJson(Map<String, dynamic> j) =>
      _receiptFromJson(j);

  static Map<String, dynamic> incomeToJson(IncomeEntry i) => _incomeToJson(i);

  static IncomeEntry incomeFromJson(Map<String, dynamic> j) =>
      _incomeFromJson(j);

  /// Borra todos los gastos e ingresos locales (panel en cero).
  static Future<void> clearAll() async {
    await _p.remove(_receiptsKey);
    await _p.remove(_incomesKey);
  }

  /// Ejecuta [clearAll] una sola vez (por clave), p. ej. reinicio de pruebas.
  /// También marca pendiente borrar la nube al iniciar sesión.
  static Future<bool> clearAllOnce(String flagKey) async {
    if (_p.getBool(flagKey) == true) return false;
    await clearAll();
    await _p.setBool(flagKey, true);
    await _p.setBool('${flagKey}_cloud_pending', true);
    return true;
  }

  static bool isCloudWipePending(String flagKey) =>
      _p.getBool('${flagKey}_cloud_pending') == true;

  static Future<void> clearCloudWipePending(String flagKey) async {
    await _p.remove('${flagKey}_cloud_pending');
  }

  static Map<String, dynamic> _paymentToJson(SettlementPayment p) => {
        'id': p.id,
        'amountCents': p.amountCents,
        'paidAt': p.paidAt.toIso8601String(),
        if (p.attachmentLabel != null) 'attachmentLabel': p.attachmentLabel,
        if (p.attachmentUrl != null) 'attachmentUrl': p.attachmentUrl,
        if (p.notes != null) 'notes': p.notes,
      };

  static SettlementPayment _paymentFromJson(Map<String, dynamic> j) {
    return SettlementPayment(
      id: j['id'] as String? ?? '',
      amountCents: (j['amountCents'] as num?)?.toInt() ?? 0,
      paidAt: DateTime.tryParse(j['paidAt'] as String? ?? '') ?? DateTime.now(),
      attachmentLabel: j['attachmentLabel'] as String?,
      attachmentUrl: j['attachmentUrl'] as String?,
      notes: j['notes'] as String?,
    );
  }

  static Map<String, dynamic> _receiptToJson(ReceiptVoucher r) => {
        'id': r.id,
        'businessId': r.businessId,
        'businessName': r.businessName,
        'supplierName': r.supplierName,
        if (r.rtn != null) 'rtn': r.rtn,
        'invoiceNumber': r.invoiceNumber,
        'invoiceDate': r.invoiceDate.toIso8601String(),
        'area': r.area.name,
        'category': r.category.name,
        'paymentMethod': r.paymentMethod.name,
        'product': r.product,
        'exemptCents': r.exemptCents,
        'taxed15Cents': r.taxed15Cents,
        'taxed18Cents': r.taxed18Cents,
        'discountCents': r.discountCents,
        'totalCents': r.totalCents,
        'attachmentLabel': r.attachmentLabel,
        if (r.notes != null) 'notes': r.notes,
        'createdAt': r.createdAt.toIso8601String(),
        if (r.attachmentUrl != null) 'attachmentUrl': r.attachmentUrl,
        'isPdf': r.isPdf,
        'isPayable': r.isPayable,
        if (r.dueDate != null) 'dueDate': r.dueDate!.toIso8601String(),
        if (r.settledAt != null) 'settledAt': r.settledAt!.toIso8601String(),
        if (r.createdByUid != null) 'createdByUid': r.createdByUid,
        if (r.createdByName != null) 'createdByName': r.createdByName,
        if (r.voidedAt != null) 'voidedAt': r.voidedAt!.toIso8601String(),
        if (r.voidedByUid != null) 'voidedByUid': r.voidedByUid,
        if (r.voidReason != null) 'voidReason': r.voidReason,
        'payments': [for (final p in r.payments) _paymentToJson(p)],
        'lines': [
          for (final line in r.lines)
            {
              'description': line.description,
              'quantity': line.quantity,
              'unitPriceCents': line.unitPriceCents,
            },
        ],
      };

  static ReceiptVoucher _receiptFromJson(Map<String, dynamic> j) {
    final linesRaw = j['lines'] as List<dynamic>? ?? const [];
    final paymentsRaw = j['payments'] as List<dynamic>? ?? const [];
    return ReceiptVoucher(
      id: j['id'] as String? ?? '',
      businessId: j['businessId'] as String? ?? '',
      businessName: j['businessName'] as String? ?? '',
      supplierName: j['supplierName'] as String? ?? '',
      rtn: j['rtn'] as String?,
      invoiceNumber: j['invoiceNumber'] as String? ?? '',
      invoiceDate:
          DateTime.tryParse(j['invoiceDate'] as String? ?? '') ?? DateTime.now(),
      area: _enumByName(ExpenseArea.values, j['area'] as String?) ??
          ExpenseArea.produccion,
      category: _enumByName(ReceiptCategory.values, j['category'] as String?) ??
          ReceiptCategory.otros,
      paymentMethod:
          _enumByName(PaymentMethod.values, j['paymentMethod'] as String?) ??
              PaymentMethod.efectivo,
      product: j['product'] as String? ?? '',
      exemptCents: (j['exemptCents'] as num?)?.toInt() ?? 0,
      taxed15Cents: (j['taxed15Cents'] as num?)?.toInt() ?? 0,
      taxed18Cents: (j['taxed18Cents'] as num?)?.toInt() ?? 0,
      discountCents: (j['discountCents'] as num?)?.toInt() ?? 0,
      totalCents: (j['totalCents'] as num?)?.toInt() ?? 0,
      attachmentLabel: j['attachmentLabel'] as String? ?? '',
      notes: j['notes'] as String?,
      createdAt:
          DateTime.tryParse(j['createdAt'] as String? ?? '') ?? DateTime.now(),
      attachmentUrl: j['attachmentUrl'] as String?,
      isPdf: j['isPdf'] as bool? ?? false,
      isPayable: j['isPayable'] as bool? ?? false,
      dueDate: DateTime.tryParse(j['dueDate'] as String? ?? ''),
      settledAt: DateTime.tryParse(j['settledAt'] as String? ?? ''),
      createdByUid: j['createdByUid'] as String?,
      createdByName: j['createdByName'] as String?,
      voidedAt: DateTime.tryParse(j['voidedAt'] as String? ?? ''),
      voidedByUid: j['voidedByUid'] as String?,
      voidReason: j['voidReason'] as String?,
      payments: [
        for (final p in paymentsRaw)
          if (p is Map<String, dynamic>)
            _paymentFromJson(p)
          else if (p is Map)
            _paymentFromJson(Map<String, dynamic>.from(p)),
      ],
      lines: [
        for (final line in linesRaw)
          if (line is Map)
            ReceiptLineItem(
              description: (line['description'] as String?) ?? '',
              quantity: (line['quantity'] as num?)?.toDouble() ?? 1,
              unitPriceCents: (line['unitPriceCents'] as num?)?.toInt() ?? 0,
            ),
      ],
    );
  }

  static Map<String, dynamic> _incomeToJson(IncomeEntry i) => {
        'id': i.id,
        'businessId': i.businessId,
        'businessName': i.businessName,
        'cliente': i.cliente,
        'invoiceNumber': i.invoiceNumber,
        'invoiceDate': i.invoiceDate.toIso8601String(),
        'description': i.description,
        'exemptCents': i.exemptCents,
        'taxed15Cents': i.taxed15Cents,
        'taxed18Cents': i.taxed18Cents,
        'discountCents': i.discountCents,
        'isvCents': i.isvCents,
        'totalCents': i.totalCents,
        'isPendingCollection': i.isPendingCollection,
        if (i.dueDate != null) 'dueDate': i.dueDate!.toIso8601String(),
        if (i.collectedAt != null) 'collectedAt': i.collectedAt!.toIso8601String(),
        if (i.notes != null) 'notes': i.notes,
        if (i.attachmentLabel != null) 'attachmentLabel': i.attachmentLabel,
        if (i.attachmentUrl != null) 'attachmentUrl': i.attachmentUrl,
        if (i.createdByUid != null) 'createdByUid': i.createdByUid,
        if (i.createdByName != null) 'createdByName': i.createdByName,
        if (i.voidedAt != null) 'voidedAt': i.voidedAt!.toIso8601String(),
        if (i.voidedByUid != null) 'voidedByUid': i.voidedByUid,
        if (i.voidReason != null) 'voidReason': i.voidReason,
        'createdAt': i.createdAt.toIso8601String(),
        'payments': [for (final p in i.payments) _paymentToJson(p)],
      };

  static IncomeEntry _incomeFromJson(Map<String, dynamic> j) {
    final paymentsRaw = j['payments'] as List<dynamic>? ?? const [];
    final exempt = (j['exemptCents'] as num?)?.toInt() ?? 0;
    final taxed15 = (j['taxed15Cents'] as num?)?.toInt() ?? 0;
    final taxed18 = (j['taxed18Cents'] as num?)?.toInt() ?? 0;
    final discount = (j['discountCents'] as num?)?.toInt() ?? 0;
    // Compat: ingresos viejos solo tenían exempt + isv.
    final legacyIsv = (j['isvCents'] as num?)?.toInt() ?? 0;
    final hasBreakdown = j.containsKey('taxed15Cents') ||
        j.containsKey('taxed18Cents') ||
        j.containsKey('discountCents');
    final total = (j['totalCents'] as num?)?.toInt() ??
        (hasBreakdown
            ? IncomeEntry.computeTotalCents(
                exemptCents: exempt,
                taxed15Cents: taxed15,
                taxed18Cents: taxed18,
                discountCents: discount,
              )
            : exempt + legacyIsv);

    return IncomeEntry(
      id: j['id'] as String? ?? '',
      businessId: j['businessId'] as String? ?? '',
      businessName: j['businessName'] as String? ?? '',
      cliente: j['cliente'] as String? ?? '',
      invoiceNumber: j['invoiceNumber'] as String? ?? '',
      invoiceDate:
          DateTime.tryParse(j['invoiceDate'] as String? ?? '') ?? DateTime.now(),
      description: j['description'] as String? ?? '',
      exemptCents: exempt,
      // Si solo había ISV manual, lo tratamos como exento+ISV ya en total;
      // gravados quedan en 0 y el total guardado preserva el monto.
      taxed15Cents: taxed15,
      taxed18Cents: taxed18,
      discountCents: discount,
      totalCents: total,
      isPendingCollection: j['isPendingCollection'] as bool? ?? false,
      dueDate: DateTime.tryParse(j['dueDate'] as String? ?? ''),
      collectedAt: DateTime.tryParse(j['collectedAt'] as String? ?? ''),
      notes: j['notes'] as String?,
      attachmentLabel: j['attachmentLabel'] as String?,
      attachmentUrl: j['attachmentUrl'] as String?,
      createdByUid: j['createdByUid'] as String?,
      createdByName: j['createdByName'] as String?,
      voidedAt: DateTime.tryParse(j['voidedAt'] as String? ?? ''),
      voidedByUid: j['voidedByUid'] as String?,
      voidReason: j['voidReason'] as String?,
      createdAt:
          DateTime.tryParse(j['createdAt'] as String? ?? '') ?? DateTime.now(),
      payments: [
        for (final p in paymentsRaw)
          if (p is Map<String, dynamic>)
            _paymentFromJson(p)
          else if (p is Map)
            _paymentFromJson(Map<String, dynamic>.from(p)),
      ],
    );
  }

  static T? _enumByName<T extends Enum>(List<T> values, String? name) {
    if (name == null) return null;
    for (final v in values) {
      if (v.name == name) return v;
    }
    return null;
  }
}
