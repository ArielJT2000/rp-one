import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/services/due_reminder_notifications.dart';
import '../../../../core/services/firebase_bootstrap.dart';
import '../../../authentication/presentation/providers/auth_providers.dart';
import '../../../businesses/domain/finance_panel_scope.dart';
import '../../../users/domain/entities/app_role.dart';
import '../../../users/domain/entities/app_user.dart';
import '../../data/finance_cloud_repository.dart';
import '../../data/local_finance_store.dart';
import '../../data/receipt_sync_service.dart';
import '../../domain/expense_area.dart';
import '../../domain/income_entry.dart';
import '../../domain/receipt_category.dart';
import '../../domain/receipt_voucher.dart';

/// Debe coincidir con la clave de wipe en [main.dart].
const kPanelWipeFlagKey = LocalFinanceStore.productionWipeKey;

/// PNG 1×1 válido (placeholder hasta que el usuario suba una foto real).
Uint8List demoReceiptImageBytes() {
  return Uint8List.fromList(
    base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
    ),
  );
}

final financeCloudRepositoryProvider = Provider<FinanceCloudRepository>((ref) {
  return FinanceCloudRepository();
});

String? _cloudCompanyId(Ref ref) {
  final bootstrap = FirebaseBootstrap.current;
  if (!bootstrap.isConfigured || bootstrap.demoMode) return null;
  if (ref.read(authRepositoryProvider).isDemoMode) return null;
  return ref.read(currentUserProvider)?.companyId;
}

/// Gastos / comprobantes — local + nube en vivo.
class ReceiptsNotifier extends Notifier<List<ReceiptVoucher>> {
  StreamSubscription<List<ReceiptVoucher>>? _cloudSub;
  String? _boundCompanyId;

  @override
  List<ReceiptVoucher> build() {
    ref.onDispose(() {
      _cloudSub?.cancel();
      _cloudSub = null;
      _boundCompanyId = null;
    });

    final loaded = LocalFinanceStore.loadReceipts();
    Future.microtask(() {
      for (final v in loaded) {
        if (v.isOpenPayable && v.dueDate != null) {
          DueReminderNotifications.instance.scheduleCredit(v);
        }
      }
    });

    ref.listen<AppUser?>(currentUserProvider, (prev, next) {
      _bindCloud(next?.companyId);
    }, fireImmediately: true);

    return loaded;
  }

  FinanceCloudRepository get _cloud => ref.read(financeCloudRepositoryProvider);

  void _bindCloud(String? companyId) {
    final can =
        companyId != null &&
        companyId.isNotEmpty &&
        _cloud.isAvailable &&
        !ref.read(authRepositoryProvider).isDemoMode;
    if (!can) {
      _cloudSub?.cancel();
      _cloudSub = null;
      _boundCompanyId = null;
      return;
    }
    if (_boundCompanyId == companyId && _cloudSub != null) return;

    _cloudSub?.cancel();
    _boundCompanyId = companyId;
    // ignore: discarded_futures
    _maybeWipeCloudThenListen(companyId);
  }

  Future<void> _maybeWipeCloudThenListen(String companyId) async {
    if (LocalFinanceStore.isCloudWipePending(kPanelWipeFlagKey)) {
      try {
        await _cloud.clearAllFinance(companyId);
        await LocalFinanceStore.clearCloudWipePending(kPanelWipeFlagKey);
        state = const [];
        _persistLocalOnly();
        debugPrint('panel cloud wipe ok');
      } catch (e, st) {
        debugPrint('panel cloud wipe failed: $e\n$st');
      }
    }
    if (_boundCompanyId != companyId) return;
    _cloudSub?.cancel();
    _cloudSub = _cloud
        .watchExpenses(companyId)
        .listen(
          _mergeFromCloud,
          onError: (Object e, StackTrace st) {
            debugPrint('watchExpenses: $e\n$st');
          },
        );
  }

  void _mergeFromCloud(List<ReceiptVoucher> remote) {
    final localById = {for (final r in state) r.id: r};
    // Nube = fuente de verdad (un wipe en cloud no debe reaparecer desde caché).
    final merged = <ReceiptVoucher>[
      for (final r in remote)
        r.copyWith(attachmentBytes: localById[r.id]?.attachmentBytes),
    ];
    merged.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    state = merged;
    _persistLocalOnly();

    for (final v in merged) {
      if (v.isOpenPayable && v.dueDate != null) {
        DueReminderNotifications.instance.scheduleCredit(v);
      }
    }
  }

  void _persistLocalOnly() {
    // ignore: discarded_futures
    LocalFinanceStore.saveReceipts(state);
  }

  Future<void> _pushExpense(ReceiptVoucher voucher) async {
    final companyId = _cloudCompanyId(ref) ?? _boundCompanyId;
    if (companyId == null) return;
    await _cloud.upsertExpense(companyId, voucher);
  }

  void add(ReceiptVoucher voucher) {
    state = [...state, voucher];
    _persistLocalOnly();
    // ignore: discarded_futures
    _pushExpense(voucher);
  }

  void update(ReceiptVoucher voucher) {
    state = [
      for (final item in state)
        if (item.id == voucher.id) voucher else item,
    ];
    _persistLocalOnly();
    // ignore: discarded_futures
    _pushExpense(voucher);
  }

  ReceiptVoucher create({
    required String businessId,
    required String businessName,
    required String supplierName,
    String? rtn,
    required String invoiceNumber,
    required DateTime invoiceDate,
    required ExpenseArea area,
    required ReceiptCategory category,
    required PaymentMethod paymentMethod,
    required String product,
    required int exemptCents,
    required int taxed15Cents,
    required int taxed18Cents,
    required int discountCents,
    required String attachmentLabel,
    String? notes,
    Uint8List? attachmentBytes,
    String? attachmentUrl,
    bool isPdf = false,
    bool? isPayable,
    DateTime? dueDate,
    String? createdByUid,
    String? createdByName,
  }) {
    final totalCents = ReceiptVoucher.computeTotalCents(
      exemptCents: exemptCents,
      taxed15Cents: taxed15Cents,
      taxed18Cents: taxed18Cents,
      discountCents: discountCents,
    );
    final payable = isPayable ?? paymentMethod.countsAsPayable;
    final voucher = ReceiptVoucher(
      id: const Uuid().v4(),
      businessId: businessId,
      businessName: businessName,
      supplierName: supplierName,
      rtn: rtn,
      invoiceNumber: invoiceNumber,
      invoiceDate: invoiceDate,
      area: area,
      category: category,
      paymentMethod: paymentMethod,
      product: product,
      exemptCents: exemptCents,
      taxed15Cents: taxed15Cents,
      taxed18Cents: taxed18Cents,
      discountCents: discountCents,
      totalCents: totalCents,
      lines: product.trim().isEmpty
          ? const []
          : [ReceiptLineItem(description: product.trim())],
      attachmentLabel: attachmentLabel,
      notes: notes,
      createdAt: DateTime.now(),
      attachmentBytes: attachmentBytes,
      attachmentUrl: attachmentUrl,
      isPdf: isPdf,
      isPayable: payable,
      dueDate: payable ? dueDate : null,
      createdByUid: createdByUid,
      createdByName: createdByName,
    );
    add(voucher);
    if (voucher.isOpenPayable && voucher.dueDate != null) {
      DueReminderNotifications.instance.scheduleCredit(voucher);
    }
    return voucher;
  }

  ReceiptVoucher? byId(String id) {
    for (final item in state) {
      if (item.id == id) return item;
    }
    return null;
  }

  /// Anula un gasto (deja de sumar en totales; no se borra).
  ReceiptVoucher? voidExpense({
    required String receiptId,
    required String voidedByUid,
    String? voidReason,
  }) {
    final current = byId(receiptId);
    if (current == null || current.isVoided) return null;
    final updated = current.copyWith(
      voidedAt: DateTime.now(),
      voidedByUid: voidedByUid,
      voidReason: voidReason,
    );
    update(updated);
    DueReminderNotifications.instance.cancelCredit(updated.id);
    return updated;
  }

  /// Abono a un gasto «Por pagar» (fiado): total o parcial.
  ReceiptVoucher? applyPayablePayment({
    required String receiptId,
    required int amountCents,
    String? attachmentLabel,
    Uint8List? attachmentBytes,
    String? attachmentUrl,
    String? notes,
  }) {
    final current = byId(receiptId);
    if (current == null || !current.isOpenPayable) return null;
    if (amountCents <= 0) return null;

    final capped = amountCents > current.remainingPayableCents
        ? current.remainingPayableCents
        : amountCents;

    final payment = SettlementPayment(
      id: const Uuid().v4(),
      amountCents: capped,
      paidAt: DateTime.now(),
      attachmentLabel: attachmentLabel,
      attachmentBytes: attachmentBytes,
      attachmentUrl: attachmentUrl,
      notes: notes,
    );
    final updatedPayments = [...current.payments, payment];
    final remaining =
        current.totalCents -
        updatedPayments.fold<int>(0, (s, p) => s + p.amountCents);
    final fullyPaid = remaining <= 0;

    final updated = current.copyWith(
      payments: updatedPayments,
      settledAt: fullyPaid ? DateTime.now() : current.settledAt,
    );
    update(updated);
    if (fullyPaid) {
      DueReminderNotifications.instance.cancelCredit(updated.id);
    }
    return updated;
  }

  List<ReceiptVoucher> sortedNewestFirst({ReceiptCategory? category}) {
    final list = category == null
        ? [...state]
        : state.where((r) => r.category == category).toList();
    list.sort((a, b) => b.invoiceDate.compareTo(a.invoiceDate));
    return list;
  }
}

final receiptsProvider =
    NotifierProvider<ReceiptsNotifier, List<ReceiptVoucher>>(
      ReceiptsNotifier.new,
    );

final receiptByIdProvider = Provider.family<ReceiptVoucher?, String>((ref, id) {
  final list = ref.watch(receiptsProvider);
  for (final item in list) {
    if (item.id == id) return item;
  }
  return null;
});

final receiptSyncServiceProvider = Provider<ReceiptSyncService>((ref) {
  return ReceiptSyncService();
});

/// Ingresos (ventas) + cobros — local + nube en vivo.
class IncomesNotifier extends Notifier<List<IncomeEntry>> {
  StreamSubscription<List<IncomeEntry>>? _cloudSub;
  String? _boundCompanyId;

  @override
  List<IncomeEntry> build() {
    ref.onDispose(() {
      _cloudSub?.cancel();
      _cloudSub = null;
      _boundCompanyId = null;
    });

    final loaded = LocalFinanceStore.loadIncomes();
    Future.microtask(() {
      for (final i in loaded) {
        if (i.isOpenPending && i.dueDate != null) {
          DueReminderNotifications.instance.scheduleCollection(i);
        }
      }
    });

    ref.listen<AppUser?>(currentUserProvider, (prev, next) {
      _bindCloud(next?.companyId);
    }, fireImmediately: true);

    return loaded;
  }

  FinanceCloudRepository get _cloud => ref.read(financeCloudRepositoryProvider);

  void _bindCloud(String? companyId) {
    final can =
        companyId != null &&
        companyId.isNotEmpty &&
        _cloud.isAvailable &&
        !ref.read(authRepositoryProvider).isDemoMode;
    if (!can) {
      _cloudSub?.cancel();
      _cloudSub = null;
      _boundCompanyId = null;
      return;
    }
    if (_boundCompanyId == companyId && _cloudSub != null) return;

    _cloudSub?.cancel();
    _boundCompanyId = companyId;
    // ignore: discarded_futures
    _maybeWipeCloudThenListen(companyId);
  }

  Future<void> _maybeWipeCloudThenListen(String companyId) async {
    if (LocalFinanceStore.isCloudWipePending(kPanelWipeFlagKey)) {
      try {
        await _cloud.clearAllFinance(companyId);
        await LocalFinanceStore.clearCloudWipePending(kPanelWipeFlagKey);
        state = const [];
        _persistLocalOnly();
        debugPrint('panel cloud wipe ok (incomes)');
      } catch (e, st) {
        debugPrint('panel cloud wipe failed: $e\n$st');
      }
    }
    if (_boundCompanyId != companyId) return;
    _cloudSub?.cancel();
    _cloudSub = _cloud
        .watchIncomes(companyId)
        .listen(
          _mergeFromCloud,
          onError: (Object e, StackTrace st) {
            debugPrint('watchIncomes: $e\n$st');
          },
        );
  }

  void _mergeFromCloud(List<IncomeEntry> remote) {
    final localById = {for (final i in state) i.id: i};
    // Nube = fuente de verdad (un wipe en cloud no debe reaparecer desde caché).
    final merged = <IncomeEntry>[
      for (final r in remote)
        r.copyWith(attachmentBytes: localById[r.id]?.attachmentBytes),
    ];
    merged.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    state = merged;
    _persistLocalOnly();

    for (final i in merged) {
      if (i.isOpenPending && i.dueDate != null) {
        DueReminderNotifications.instance.scheduleCollection(i);
      }
    }
  }

  void _persistLocalOnly() {
    // ignore: discarded_futures
    LocalFinanceStore.saveIncomes(state);
  }

  Future<void> _pushIncome(IncomeEntry entry) async {
    final companyId = _cloudCompanyId(ref) ?? _boundCompanyId;
    if (companyId == null) return;
    await _cloud.upsertIncome(companyId, entry);
  }

  IncomeEntry add({
    required String businessId,
    required String businessName,
    required String cliente,
    required String invoiceNumber,
    required DateTime invoiceDate,
    required String description,
    required int exemptCents,
    int taxed15Cents = 0,
    int taxed18Cents = 0,
    int discountCents = 0,
    required bool isPendingCollection,
    String? notes,
    DateTime? dueDate,
    String? attachmentLabel,
    Uint8List? attachmentBytes,
    String? attachmentUrl,
    String? createdByUid,
    String? createdByName,
  }) {
    final totalCents = IncomeEntry.computeTotalCents(
      exemptCents: exemptCents,
      taxed15Cents: taxed15Cents,
      taxed18Cents: taxed18Cents,
      discountCents: discountCents,
    );
    final entry = IncomeEntry(
      id: const Uuid().v4(),
      businessId: businessId,
      businessName: businessName,
      cliente: cliente,
      invoiceNumber: invoiceNumber,
      invoiceDate: invoiceDate,
      description: description,
      exemptCents: exemptCents,
      taxed15Cents: taxed15Cents,
      taxed18Cents: taxed18Cents,
      discountCents: discountCents,
      totalCents: totalCents,
      isPendingCollection: isPendingCollection,
      dueDate: isPendingCollection ? dueDate : null,
      notes: notes,
      attachmentLabel: attachmentLabel,
      attachmentBytes: attachmentBytes,
      attachmentUrl: attachmentUrl,
      createdByUid: createdByUid,
      createdByName: createdByName,
      createdAt: DateTime.now(),
    );
    state = [...state, entry];
    _persistLocalOnly();
    // ignore: discarded_futures
    _pushIncome(entry);
    if (entry.isOpenPending && entry.dueDate != null) {
      DueReminderNotifications.instance.scheduleCollection(entry);
    }
    return entry;
  }

  IncomeEntry? byId(String id) {
    for (final item in state) {
      if (item.id == id) return item;
    }
    return null;
  }

  void update(IncomeEntry entry) {
    state = [
      for (final item in state)
        if (item.id == entry.id) entry else item,
    ];
    _persistLocalOnly();
    // ignore: discarded_futures
    _pushIncome(entry);
  }

  /// Anula un ingreso (deja de sumar en totales; no se borra).
  IncomeEntry? voidIncome({
    required String incomeId,
    required String voidedByUid,
    String? voidReason,
  }) {
    final current = byId(incomeId);
    if (current == null || current.isVoided) return null;
    final updated = current.copyWith(
      voidedAt: DateTime.now(),
      voidedByUid: voidedByUid,
      voidReason: voidReason,
    );
    update(updated);
    DueReminderNotifications.instance.cancelCollection(updated.id);
    return updated;
  }

  /// Aplica un cobro (todo el saldo o parcial) y opcional comprobante.
  IncomeEntry? applyCollection({
    required String incomeId,
    required int amountCents,
    String? attachmentLabel,
    Uint8List? attachmentBytes,
    String? attachmentUrl,
    String? notes,
  }) {
    final current = byId(incomeId);
    if (current == null || !current.isOpenPending) return null;
    if (amountCents <= 0) return null;

    final capped = amountCents > current.remainingCents
        ? current.remainingCents
        : amountCents;

    final payment = CollectionPayment(
      id: const Uuid().v4(),
      amountCents: capped,
      paidAt: DateTime.now(),
      attachmentLabel: attachmentLabel,
      attachmentBytes: attachmentBytes,
      attachmentUrl: attachmentUrl,
      notes: notes,
    );

    final updatedPayments = [...current.payments, payment];
    final remaining =
        current.totalCents -
        updatedPayments.fold<int>(0, (s, p) => s + p.amountCents);
    final fullyPaid = remaining <= 0;

    final updated = current.copyWith(
      payments: updatedPayments,
      collectedAt: fullyPaid ? DateTime.now() : current.collectedAt,
    );

    state = [
      for (final item in state)
        if (item.id == incomeId) updated else item,
    ];
    _persistLocalOnly();
    // ignore: discarded_futures
    _pushIncome(updated);
    if (fullyPaid) {
      DueReminderNotifications.instance.cancelCollection(updated.id);
    }
    return updated;
  }

  @Deprecated('Usar applyCollection')
  void markCollected(String id) {
    final item = byId(id);
    if (item == null || !item.isOpenPending) return;
    applyCollection(incomeId: id, amountCents: item.remainingCents);
  }
}

final incomesProvider = NotifierProvider<IncomesNotifier, List<IncomeEntry>>(
  IncomesNotifier.new,
);

/// Cobros abiertos filtrados por alcance del panel (Pepsi / Tortillería / Sigua).
final openPendingIncomesProvider =
    Provider.family<List<IncomeEntry>, FinancePanelScope>((ref, scope) {
      final list =
          ref
              .watch(incomesProvider)
              .where(
                (i) => i.isOpenPending && scope.matchesBusinessId(i.businessId),
              )
              .toList()
            ..sort((a, b) => b.invoiceDate.compareTo(a.invoiceDate));
      return list;
    });

/// Gastos a crédito / fiado aún abiertos.
final openPayableExpensesProvider =
    Provider.family<List<ReceiptVoucher>, FinancePanelScope>((ref, scope) {
      final list =
          ref
              .watch(receiptsProvider)
              .where(
                (e) => e.isOpenPayable && scope.matchesBusinessId(e.businessId),
              )
              .toList()
            ..sort((a, b) => b.invoiceDate.compareTo(a.invoiceDate));
      return list;
    });

/// Créditos abiertos con fecha a pagar vencida o por vencer (≤ 3 días).
final creditDueRemindersProvider = Provider<List<ReceiptVoucher>>((ref) {
  final list =
      ref
          .watch(receiptsProvider)
          .where((e) => e.isOpenPayable && e.dueDate != null && e.isDueSoon)
          .toList()
        ..sort((a, b) {
          final da = a.daysUntilDue ?? 999;
          final db = b.daysUntilDue ?? 999;
          return da.compareTo(db);
        });
  return list;
});

/// Créditos vencidos (fecha a pagar ya pasó).
final overdueCreditsProvider =
    Provider.family<List<ReceiptVoucher>, FinancePanelScope>((ref, scope) {
      final list =
          ref
              .watch(receiptsProvider)
              .where(
                (e) =>
                    e.isOpenPayable &&
                    e.isOverdue &&
                    scope.matchesBusinessId(e.businessId),
              )
              .toList()
            ..sort(
              (a, b) => (a.daysUntilDue ?? 0).compareTo(b.daysUntilDue ?? 0),
            );
      return list;
    });

/// Cobros pendientes vencidos (fecha de cobro ya pasó).
final overdueCollectionsProvider =
    Provider.family<List<IncomeEntry>, FinancePanelScope>((ref, scope) {
      final list =
          ref
              .watch(incomesProvider)
              .where(
                (e) =>
                    e.isOpenPending &&
                    e.isOverdue &&
                    scope.matchesBusinessId(e.businessId),
              )
              .toList()
            ..sort(
              (a, b) => (a.daysUntilDue ?? 0).compareTo(b.daysUntilDue ?? 0),
            );
      return list;
    });

const kFinanceEditWindowDays = 30;

/// ¿Puede el usuario corregir este registro?
/// - Admin / superAdmin: cualquier factura no anulada.
/// - Cajero: solo las propias, últimos [kFinanceEditWindowDays] días.
bool canEditFinanceRecord({
  required AppUser user,
  required String? createdByUid,
  required DateTime createdAt,
  required bool isVoided,
}) {
  if (!user.can(AppPermission.editFinanceEntries)) return false;
  if (isVoided) return false;

  if (user.role == AppRole.admin || user.role == AppRole.superAdmin) {
    return true;
  }

  if (user.role == AppRole.cashier) {
    final cutoff = DateTime.now().subtract(
      const Duration(days: kFinanceEditWindowDays),
    );
    if (createdAt.isBefore(cutoff)) return false;
    return createdByUid != null && createdByUid == user.uid;
  }

  return false;
}

/// Ingresos editables (últimos 30 días, según rol).
final editableIncomesProvider = Provider<List<IncomeEntry>>((ref) {
  final user = ref.watch(currentUserProvider);
  if (user == null || !user.can(AppPermission.editFinanceEntries)) {
    return const [];
  }
  final list =
      ref
          .watch(incomesProvider)
          .where(
            (i) => canEditFinanceRecord(
              user: user,
              createdByUid: i.createdByUid,
              createdAt: i.createdAt,
              isVoided: i.isVoided,
            ),
          )
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  return list;
});

/// Gastos editables (últimos 30 días, según rol).
final editableExpensesProvider = Provider<List<ReceiptVoucher>>((ref) {
  final user = ref.watch(currentUserProvider);
  if (user == null || !user.can(AppPermission.editFinanceEntries)) {
    return const [];
  }
  final list =
      ref
          .watch(receiptsProvider)
          .where(
            (e) => canEditFinanceRecord(
              user: user,
              createdByUid: e.createdByUid,
              createdAt: e.createdAt,
              isVoided: e.isVoided,
            ),
          )
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  return list;
});
