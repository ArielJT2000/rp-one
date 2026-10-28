import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../businesses/domain/finance_panel_scope.dart';
import '../../receipts/domain/income_entry.dart';
import '../../receipts/domain/receipt_voucher.dart';

export '../../businesses/domain/finance_panel_scope.dart';

class FinancePanelScopeNotifier extends Notifier<FinancePanelScope> {
  @override
  FinancePanelScope build() => FinancePanelScope.all;

  void select(FinancePanelScope scope) => state = scope;
}

final financePanelScopeProvider =
    NotifierProvider<FinancePanelScopeNotifier, FinancePanelScope>(
  FinancePanelScopeNotifier.new,
);

/// Totales del panel en centavos (desde gastos e ingresos registrados).
class FinancePanelSnapshot {
  const FinancePanelSnapshot({
    required this.incomeCents,
    required this.expenseCents,
    required this.payableCents,
    required this.pendingCollectionCents,
  });

  final int incomeCents;
  final int expenseCents;
  /// Gastos marcados «Por pagar».
  final int payableCents;
  /// Saldo restante de cobros pendientes.
  final int pendingCollectionCents;

  int get resultCents => incomeCents - expenseCents;

  static const FinancePanelSnapshot empty = FinancePanelSnapshot(
    incomeCents: 0,
    expenseCents: 0,
    payableCents: 0,
    pendingCollectionCents: 0,
  );

  /// Agrega gastos + ingresos del mes (y opcionalmente filtrados por negocio).
  static FinancePanelSnapshot fromEntries({
    required List<ReceiptVoucher> expenses,
    required List<IncomeEntry> incomes,
    required FinancePanelScope scope,
    required DateTime period,
  }) {
    final year = period.year;
    final month = period.month;

    bool inPeriod(DateTime d) => d.year == year && d.month == month;

    var income = 0;
    var expense = 0;
    var payable = 0;
    var pending = 0;

    for (final e in expenses) {
      if (e.isVoided) continue;
      if (!scope.matchesBusinessId(e.businessId)) continue;
      if (!inPeriod(e.invoiceDate)) continue;
      // Fiado / por pagar: solo lo ya saldado entra en Gastos.
      expense += e.isPayable ? e.paidCents : e.totalCents;
      if (e.isOpenPayable) payable += e.remainingPayableCents;
    }
    for (final i in incomes) {
      if (i.isVoided) continue;
      if (!scope.matchesBusinessId(i.businessId)) continue;
      if (!inPeriod(i.invoiceDate)) continue;
      // Cobro pendiente: solo lo ya saldado entra en Ingresos.
      // Contado / al contado: el total completo.
      income += i.isPendingCollection ? i.collectedCents : i.totalCents;
      if (i.isOpenPending) pending += i.remainingCents;
    }

    return FinancePanelSnapshot(
      incomeCents: income,
      expenseCents: expense,
      payableCents: payable,
      pendingCollectionCents: pending,
    );
  }
}

String formatLempiras(int cents) {
  final formatter = NumberFormat('#,##0.00', 'en_US');
  return 'L ${formatter.format(cents / 100)}';
}

/// Etiqueta del periodo del panel (siempre mes/año actuales).
String financePanelPeriodLabel(DateTime date, {bool monthOnly = false}) {
  const months = [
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
  return '${months[date.month - 1]} ${date.year}';
}
