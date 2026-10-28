import 'dart:typed_data';

import 'package:equatable/equatable.dart';

import 'settlement_payment.dart';

export 'settlement_payment.dart';

/// Alias histórico (cobros de ingresos).
typedef CollectionPayment = SettlementPayment;

/// Ingreso (venta) → Ventas + panel. Si es cobro pendiente, lleva saldo.
class IncomeEntry extends Equatable {
  const IncomeEntry({
    required this.id,
    required this.businessId,
    required this.businessName,
    required this.cliente,
    required this.invoiceNumber,
    required this.invoiceDate,
    required this.description,
    required this.exemptCents,
    required this.taxed15Cents,
    required this.taxed18Cents,
    required this.discountCents,
    required this.totalCents,
    required this.isPendingCollection,
    required this.createdAt,
    this.dueDate,
    this.collectedAt,
    this.notes,
    this.attachmentLabel,
    this.attachmentBytes,
    this.attachmentUrl,
    this.createdByUid,
    this.createdByName,
    this.voidedAt,
    this.voidedByUid,
    this.voidReason,
    this.payments = const [],
  });

  final String id;
  final String businessId;
  final String businessName;
  final String cliente;
  final String invoiceNumber;
  final DateTime invoiceDate;
  final String description;
  final int exemptCents;
  final int taxed15Cents;
  final int taxed18Cents;
  final int discountCents;
  final int totalCents;
  final bool isPendingCollection;
  /// Fecha límite para cobrar (recordatorios / facturas vencidas).
  final DateTime? dueDate;
  final DateTime? collectedAt;
  final String? notes;
  final String? attachmentLabel;
  final Uint8List? attachmentBytes;
  final String? attachmentUrl;
  final String? createdByUid;
  final String? createdByName;
  final DateTime? voidedAt;
  final String? voidedByUid;
  final String? voidReason;
  final DateTime createdAt;
  final List<SettlementPayment> payments;

  bool get isVoided => voidedAt != null;

  int get isv15Cents => (taxed15Cents * 0.15).round();
  int get isv18Cents => (taxed18Cents * 0.18).round();

  /// ISV total (15% + 18%), para Sheets / compat.
  int get isvCents => isv15Cents + isv18Cents;

  int get subtotalCents =>
      exemptCents + taxed15Cents + taxed18Cents - discountCents;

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

  int get collectedCents =>
      payments.fold<int>(0, (sum, p) => sum + p.amountCents);

  int get remainingCents {
    if (isVoided || !isPendingCollection) return 0;
    final left = totalCents - collectedCents;
    return left < 0 ? 0 : left;
  }

  bool get isOpenPending =>
      !isVoided && isPendingCollection && remainingCents > 0;

  bool get isFullyCollected =>
      !isVoided &&
      isPendingCollection &&
      remainingCents == 0 &&
      payments.isNotEmpty;

  int? get daysUntilDue {
    if (!isOpenPending || dueDate == null) return null;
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

  /// Dentro de la ventana de corrección (días desde createdAt).
  bool isWithinEditWindow({int days = 30, DateTime? now}) {
    final ref = now ?? DateTime.now();
    final cutoff = ref.subtract(Duration(days: days));
    return !createdAt.isBefore(cutoff);
  }

  IncomeEntry copyWith({
    String? businessId,
    String? businessName,
    String? cliente,
    String? invoiceNumber,
    DateTime? invoiceDate,
    String? description,
    int? exemptCents,
    int? taxed15Cents,
    int? taxed18Cents,
    int? discountCents,
    int? totalCents,
    bool? isPendingCollection,
    DateTime? dueDate,
    bool clearDueDate = false,
    DateTime? collectedAt,
    bool clearCollectedAt = false,
    String? notes,
    String? attachmentLabel,
    Uint8List? attachmentBytes,
    String? attachmentUrl,
    String? createdByUid,
    String? createdByName,
    DateTime? voidedAt,
    bool clearVoided = false,
    String? voidedByUid,
    String? voidReason,
    List<SettlementPayment>? payments,
  }) {
    return IncomeEntry(
      id: id,
      businessId: businessId ?? this.businessId,
      businessName: businessName ?? this.businessName,
      cliente: cliente ?? this.cliente,
      invoiceNumber: invoiceNumber ?? this.invoiceNumber,
      invoiceDate: invoiceDate ?? this.invoiceDate,
      description: description ?? this.description,
      exemptCents: exemptCents ?? this.exemptCents,
      taxed15Cents: taxed15Cents ?? this.taxed15Cents,
      taxed18Cents: taxed18Cents ?? this.taxed18Cents,
      discountCents: discountCents ?? this.discountCents,
      totalCents: totalCents ?? this.totalCents,
      isPendingCollection: isPendingCollection ?? this.isPendingCollection,
      dueDate: clearDueDate ? null : (dueDate ?? this.dueDate),
      collectedAt:
          clearCollectedAt ? null : (collectedAt ?? this.collectedAt),
      notes: notes ?? this.notes,
      attachmentLabel: attachmentLabel ?? this.attachmentLabel,
      attachmentBytes: attachmentBytes ?? this.attachmentBytes,
      attachmentUrl: attachmentUrl ?? this.attachmentUrl,
      createdByUid: createdByUid ?? this.createdByUid,
      createdByName: createdByName ?? this.createdByName,
      voidedAt: clearVoided ? null : (voidedAt ?? this.voidedAt),
      voidedByUid: clearVoided ? null : (voidedByUid ?? this.voidedByUid),
      voidReason: clearVoided ? null : (voidReason ?? this.voidReason),
      createdAt: createdAt,
      payments: payments ?? this.payments,
    );
  }

  @override
  List<Object?> get props => [
        id,
        businessId,
        businessName,
        cliente,
        invoiceNumber,
        invoiceDate,
        description,
        exemptCents,
        taxed15Cents,
        taxed18Cents,
        discountCents,
        totalCents,
        isPendingCollection,
        dueDate,
        collectedAt,
        notes,
        attachmentLabel,
        attachmentBytes,
        attachmentUrl,
        createdByUid,
        createdByName,
        voidedAt,
        voidedByUid,
        voidReason,
        createdAt,
        payments,
      ];
}
