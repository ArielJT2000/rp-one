import 'dart:typed_data';

import 'package:equatable/equatable.dart';

import 'expense_area.dart';
import 'receipt_category.dart';
import 'settlement_payment.dart';

/// Línea opcional (compat); el Excel de Gastos usa un solo Producto por fila.
class ReceiptLineItem extends Equatable {
  const ReceiptLineItem({
    required this.description,
    this.quantity = 1,
    this.unitPriceCents = 0,
  });

  final String description;
  final double quantity;
  final int unitPriceCents;

  int get lineTotalCents => (quantity * unitPriceCents).round();

  @override
  List<Object?> get props => [description, quantity, unitPriceCents];
}

/// Comprobante / gasto. Si es «Por pagar» (fiado), lleva saldo hasta saldarlo.
class ReceiptVoucher extends Equatable {
  const ReceiptVoucher({
    required this.id,
    required this.businessId,
    required this.businessName,
    required this.supplierName,
    required this.invoiceNumber,
    required this.invoiceDate,
    required this.area,
    required this.category,
    required this.paymentMethod,
    required this.product,
    required this.exemptCents,
    required this.taxed15Cents,
    required this.taxed18Cents,
    required this.discountCents,
    required this.totalCents,
    required this.attachmentLabel,
    required this.createdAt,
    this.rtn,
    this.notes,
    this.attachmentBytes,
    this.attachmentUrl,
    this.isPdf = false,
    this.isPayable = false,
    this.dueDate,
    this.settledAt,
    this.createdByUid,
    this.createdByName,
    this.voidedAt,
    this.voidedByUid,
    this.voidReason,
    this.payments = const [],
    this.lines = const [],
  });

  final String id;
  final String businessId;
  final String businessName;
  final String supplierName;
  final String? rtn;
  final String invoiceNumber;
  final DateTime invoiceDate;
  final ExpenseArea area;
  final ReceiptCategory category;
  final PaymentMethod paymentMethod;
  final String product;
  final int exemptCents;
  final int taxed15Cents;
  final int taxed18Cents;
  final int discountCents;
  final int totalCents;
  final List<ReceiptLineItem> lines;
  final String attachmentLabel;
  final String? notes;
  final DateTime createdAt;
  final Uint8List? attachmentBytes;
  final String? attachmentUrl;
  final bool isPdf;
  /// Compra a crédito / fiado.
  final bool isPayable;
  /// Fecha límite para saldar el crédito (recordatorios).
  final DateTime? dueDate;
  final DateTime? settledAt;
  final String? createdByUid;
  final String? createdByName;
  final DateTime? voidedAt;
  final String? voidedByUid;
  final String? voidReason;
  final List<SettlementPayment> payments;

  bool get isVoided => voidedAt != null;

  int get isv15Cents => (taxed15Cents * 0.15).round();
  int get isv18Cents => (taxed18Cents * 0.18).round();

  int get paidCents =>
      payments.fold<int>(0, (sum, p) => sum + p.amountCents);

  /// Saldo aún por pagar (0 si no es fiado o ya está saldado).
  int get remainingPayableCents {
    if (isVoided || !isPayable) return 0;
    final left = totalCents - paidCents;
    return left < 0 ? 0 : left;
  }

  bool get isOpenPayable =>
      !isVoided && isPayable && remainingPayableCents > 0;

  /// Días hasta el vencimiento (negativo = vencido). Null si no hay fecha.
  int? get daysUntilDue {
    if (!isOpenPayable || dueDate == null) return null;
    final today = DateTime.now();
    final due = DateTime(dueDate!.year, dueDate!.month, dueDate!.day);
    final start = DateTime(today.year, today.month, today.day);
    return due.difference(start).inDays;
  }

  bool get isDueSoon {
    final d = daysUntilDue;
    return d != null && d <= 3;
  }

  bool get isOverdue {
    final d = daysUntilDue;
    return d != null && d < 0;
  }

  static int computeTotalCents({
    required int exemptCents,
    required int taxed15Cents,
    required int taxed18Cents,
    required int discountCents,
  }) {
    final isv15 = (taxed15Cents * 0.15).round();
    final isv18 = (taxed18Cents * 0.18).round();
    return exemptCents +
        taxed15Cents +
        isv15 +
        taxed18Cents +
        isv18 -
        discountCents;
  }

  bool get hasImagePreview =>
      !isPdf && attachmentBytes != null && attachmentBytes!.isNotEmpty;

  bool isWithinEditWindow({int days = 30, DateTime? now}) {
    final ref = now ?? DateTime.now();
    final cutoff = ref.subtract(Duration(days: days));
    return !createdAt.isBefore(cutoff);
  }

  ReceiptVoucher copyWith({
    String? businessId,
    String? businessName,
    String? supplierName,
    String? rtn,
    String? invoiceNumber,
    DateTime? invoiceDate,
    ExpenseArea? area,
    ReceiptCategory? category,
    PaymentMethod? paymentMethod,
    String? product,
    int? exemptCents,
    int? taxed15Cents,
    int? taxed18Cents,
    int? discountCents,
    int? totalCents,
    List<ReceiptLineItem>? lines,
    String? attachmentLabel,
    String? attachmentUrl,
    Uint8List? attachmentBytes,
    bool? isPdf,
    bool? isPayable,
    DateTime? dueDate,
    bool clearDueDate = false,
    DateTime? settledAt,
    bool clearSettledAt = false,
    String? notes,
    String? createdByUid,
    String? createdByName,
    DateTime? voidedAt,
    bool clearVoided = false,
    String? voidedByUid,
    String? voidReason,
    List<SettlementPayment>? payments,
  }) {
    return ReceiptVoucher(
      id: id,
      businessId: businessId ?? this.businessId,
      businessName: businessName ?? this.businessName,
      supplierName: supplierName ?? this.supplierName,
      rtn: rtn ?? this.rtn,
      invoiceNumber: invoiceNumber ?? this.invoiceNumber,
      invoiceDate: invoiceDate ?? this.invoiceDate,
      area: area ?? this.area,
      category: category ?? this.category,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      product: product ?? this.product,
      exemptCents: exemptCents ?? this.exemptCents,
      taxed15Cents: taxed15Cents ?? this.taxed15Cents,
      taxed18Cents: taxed18Cents ?? this.taxed18Cents,
      discountCents: discountCents ?? this.discountCents,
      totalCents: totalCents ?? this.totalCents,
      lines: lines ?? this.lines,
      attachmentLabel: attachmentLabel ?? this.attachmentLabel,
      notes: notes ?? this.notes,
      createdAt: createdAt,
      attachmentBytes: attachmentBytes ?? this.attachmentBytes,
      attachmentUrl: attachmentUrl ?? this.attachmentUrl,
      isPdf: isPdf ?? this.isPdf,
      isPayable: isPayable ?? this.isPayable,
      dueDate: clearDueDate ? null : (dueDate ?? this.dueDate),
      settledAt: clearSettledAt ? null : (settledAt ?? this.settledAt),
      createdByUid: createdByUid ?? this.createdByUid,
      createdByName: createdByName ?? this.createdByName,
      voidedAt: clearVoided ? null : (voidedAt ?? this.voidedAt),
      voidedByUid: clearVoided ? null : (voidedByUid ?? this.voidedByUid),
      voidReason: clearVoided ? null : (voidReason ?? this.voidReason),
      payments: payments ?? this.payments,
    );
  }

  @override
  List<Object?> get props => [
        id,
        businessId,
        businessName,
        supplierName,
        rtn,
        invoiceNumber,
        invoiceDate,
        area,
        category,
        paymentMethod,
        product,
        exemptCents,
        taxed15Cents,
        taxed18Cents,
        discountCents,
        totalCents,
        lines,
        attachmentLabel,
        notes,
        createdAt,
        attachmentBytes,
        attachmentUrl,
        isPdf,
        isPayable,
        dueDate,
        settledAt,
        createdByUid,
        createdByName,
        voidedAt,
        voidedByUid,
        voidReason,
        payments,
      ];
}
