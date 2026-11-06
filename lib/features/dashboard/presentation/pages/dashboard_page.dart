import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../authentication/presentation/providers/auth_providers.dart';
import '../../../exports/presentation/widgets/download_excel_sheet.dart';
import '../../../receipts/presentation/providers/receipts_provider.dart';
import '../../../receipts/presentation/widgets/credit_due_banner.dart';
import '../../../users/domain/entities/app_role.dart';
import '../demo_panel_data.dart';
import '../widgets/overdue_invoices_section.dart';

/// Panel financiero: métricas + FAB de creación (sin menú redundante).
class DashboardPage extends ConsumerWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final scope = ref.watch(financePanelScopeProvider);
    final expenses = ref.watch(receiptsProvider);
    final incomes = ref.watch(incomesProvider); // rebuild panel al saldar
    final snapshot = FinancePanelSnapshot.fromEntries(
      expenses: expenses,
      incomes: incomes,
      scope: scope,
      period: DateTime.now(),
    );
    final maxAmount = [
      snapshot.incomeCents,
      snapshot.expenseCents,
      snapshot.pendingCollectionCents,
      snapshot.payableCents,
      1,
    ].reduce((a, b) => a > b ? a : b);
    final canViewDashboard =
        user?.can(AppPermission.viewDashboard) ?? false;
    final canViewTotals =
        user?.can(AppPermission.viewFinancialTotals) ?? false;
    final canCreateIncome = user?.can(AppPermission.createIncome) ?? false;
    final canCreateExpense = user?.can(AppPermission.createExpense) ?? false;
    final canEditEntries =
        user?.can(AppPermission.editFinanceEntries) ?? false;
    final canViewReceipts = user?.can(AppPermission.viewReceipts) ?? false;
    final receiptCount = ref.watch(receiptsProvider).length;
    final showFab = canCreateIncome || canCreateExpense;

    return CreditDueReminderHost(
      child: Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: showFab
          ? FloatingActionButton(
              onPressed: () => _openActionsSheet(
                context,
                canCreateIncome: canCreateIncome,
                canCreateExpense: canCreateExpense,
                canSettle: canViewTotals,
                canEditEntries: canEditEntries,
              ),
              backgroundColor: AppColors.panelChip,
              foregroundColor: AppColors.white,
              child: const Icon(Icons.add),
            )
          : null,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 88),
        children: [
          Text(
            canViewTotals ? 'Panel financiero' : 'Registrar movimientos',
            style: const TextStyle(
              color: AppColors.white,
              fontSize: 32,
              fontWeight: FontWeight.w700,
              height: 1.1,
            ),
          ),
          if (canViewDashboard && !canViewTotals) ...[
            const SizedBox(height: 24),
            if (canCreateIncome)
              _CashierActionCard(
                icon: Icons.trending_up,
                iconColor: AppColors.income,
                title: 'Registrar ingreso',
                subtitle: 'Venta o cobro nuevo',
                onTap: () => context.push('/ingreso'),
              ),
            if (canCreateIncome && canCreateExpense) const SizedBox(height: 12),
            if (canCreateExpense)
              _CashierActionCard(
                icon: Icons.trending_down,
                iconColor: AppColors.expense,
                title: 'Registrar gasto',
                subtitle: 'Factura o comprobante',
                onTap: () => context.push('/comprobante'),
              ),
            if (canEditEntries) ...[
              const SizedBox(height: 12),
              _CashierActionCard(
                icon: Icons.edit_note_outlined,
                iconColor: AppColors.pending,
                title: 'Modificar datos',
                subtitle: 'Corregir o anular facturas',
                onTap: () => context.push('/modificar-datos'),
              ),
            ],
          ] else if (canViewDashboard && canViewTotals) ...[
            const SizedBox(height: 16),
            const CreditDueBanner(),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final item in FinancePanelScope.values) ...[
                    _ScopeChip(
                      label: item.label,
                      selected: item == scope,
                      onTap: () => ref
                          .read(financePanelScopeProvider.notifier)
                          .select(item),
                    ),
                    const SizedBox(width: 8),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: _MetricCard(
                    icon: Icons.trending_up,
                    iconColor: AppColors.income,
                    label: 'Ingresos',
                    value: formatLempiras(snapshot.incomeCents),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _MetricCard(
                    icon: Icons.trending_down,
                    iconColor: AppColors.expense,
                    label: 'Gastos',
                    value: formatLempiras(snapshot.expenseCents),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _MetricCard(
                    icon: Icons.show_chart,
                    iconColor: AppColors.income,
                    label: 'Resultado estimado',
                    value: formatLempiras(snapshot.resultCents),
                    // Menor a L 1.00 → rojo; si no, blanco.
                    valueColor: snapshot.resultCents < 100
                        ? AppColors.expense
                        : AppColors.white,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: () => context.push('/saldar-por-pagar'),
                      borderRadius: BorderRadius.circular(18),
                      child: _MetricCard(
                        icon: Icons.schedule,
                        iconColor: AppColors.pending,
                        label: 'Crédito pendiente',
                        value: formatLempiras(snapshot.payableCents),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () => context.push('/saldar-cobro'),
                borderRadius: BorderRadius.circular(18),
                child: _MetricCard(
                  icon: Icons.payments_outlined,
                  iconColor: AppColors.pending,
                  label: 'Cobro pendiente',
                  value: formatLempiras(snapshot.pendingCollectionCents),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _SettleActionButton(
                    label: 'Saldar crédito',
                    onTap: () => context.push('/saldar-por-pagar'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _SettleActionButton(
                    label: 'Saldar cobro',
                    onTap: () => context.push('/saldar-cobro'),
                  ),
                ),
              ],
            ),
            if (canViewTotals) ...[
              const SizedBox(height: 12),
              _SettleActionButton(
                label: 'Descargar Excel',
                onTap: () => showDownloadExcelSheet(context),
              ),
            ],
            if (canEditEntries) ...[
              const SizedBox(height: 12),
              _SettleActionButton(
                label: 'Modificar datos',
                onTap: () => context.push('/modificar-datos'),
              ),
            ],
            const SizedBox(height: 28),
            const OverdueInvoicesSection(),
            const SizedBox(height: 28),
            const Text(
              'Distribución financiera',
              style: TextStyle(
                color: AppColors.white,
                fontSize: 26,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 18),
            _DistributionRow(
              label: 'Ingresos',
              amount: formatLempiras(snapshot.incomeCents),
              fraction: snapshot.incomeCents / maxAmount,
              color: AppColors.incomeBar,
            ),
            const SizedBox(height: 16),
            _DistributionRow(
              label: 'Gastos',
              amount: formatLempiras(snapshot.expenseCents),
              fraction: snapshot.expenseCents / maxAmount,
              color: AppColors.expenseBar,
            ),
            if (snapshot.payableCents > 0) ...[
              const SizedBox(height: 16),
              _DistributionRow(
                label: 'Crédito pendiente',
                amount: formatLempiras(snapshot.payableCents),
                fraction: snapshot.payableCents / maxAmount,
                color: AppColors.expenseBar,
              ),
            ],
            if (snapshot.pendingCollectionCents > 0) ...[
              const SizedBox(height: 16),
              _DistributionRow(
                label: 'Cobro pendiente',
                amount: formatLempiras(snapshot.pendingCollectionCents),
                fraction: snapshot.pendingCollectionCents / maxAmount,
                color: AppColors.pending,
              ),
            ],
            if (canViewReceipts) ...[
              const SizedBox(height: 28),
              Material(
                color: AppColors.panelCard,
                borderRadius: BorderRadius.circular(18),
                child: InkWell(
                  onTap: () => context.push('/comprobantes'),
                  borderRadius: BorderRadius.circular(18),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.receipt_long,
                          color: AppColors.white,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Ver comprobantes',
                                style: TextStyle(
                                  color: AppColors.white,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 17,
                                ),
                              ),
                              Text(
                                '$receiptCount registrados · datos e imágenes',
                                style: const TextStyle(
                                  color: AppColors.panelMuted,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.chevron_right,
                          color: Colors.white70,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ] else ...[
            const SizedBox(height: 48),
            const Text(
              'No tienes permiso para ver el panel financiero.',
              style: TextStyle(color: AppColors.panelMuted, fontSize: 16),
            ),
          ],
        ],
      ),
    ),
    );
  }

  Future<void> _openActionsSheet(
    BuildContext context, {
    required bool canCreateIncome,
    required bool canCreateExpense,
    required bool canSettle,
    required bool canEditEntries,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.panelCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 12, 8, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.panelChip,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
                const SizedBox(height: 12),
                if (canCreateIncome)
                  ListTile(
                    leading: const Icon(
                      Icons.trending_up,
                      color: AppColors.income,
                    ),
                    title: const Text(
                      'Registrar ingreso',
                      style: TextStyle(color: AppColors.white),
                    ),
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      context.push('/ingreso');
                    },
                  ),
                if (canCreateExpense)
                  ListTile(
                    leading: const Icon(
                      Icons.trending_down,
                      color: AppColors.expense,
                    ),
                    title: const Text(
                      'Registrar gasto',
                      style: TextStyle(color: AppColors.white),
                    ),
                    subtitle: const Text(
                      'Incluye adjuntar comprobante',
                      style: TextStyle(
                        color: AppColors.panelMuted,
                        fontSize: 13,
                      ),
                    ),
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      context.push('/comprobante');
                    },
                  ),
                if (canEditEntries)
                  ListTile(
                    leading: const Icon(
                      Icons.edit_note_outlined,
                      color: AppColors.pending,
                    ),
                    title: const Text(
                      'Modificar datos',
                      style: TextStyle(color: AppColors.white),
                    ),
                    subtitle: const Text(
                      'Corregir o anular facturas',
                      style: TextStyle(
                        color: AppColors.panelMuted,
                        fontSize: 13,
                      ),
                    ),
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      context.push('/modificar-datos');
                    },
                  ),
                if (canSettle && canCreateIncome)
                  ListTile(
                    leading: const Icon(
                      Icons.payments_outlined,
                      color: AppColors.pending,
                    ),
                    title: const Text(
                      'Saldar cobro',
                      style: TextStyle(color: AppColors.white),
                    ),
                    subtitle: const Text(
                      'Cobro total o parcial + comprobante',
                      style: TextStyle(
                        color: AppColors.panelMuted,
                        fontSize: 13,
                      ),
                    ),
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      context.push('/saldar-cobro');
                    },
                  ),
                if (canSettle && canCreateExpense)
                  ListTile(
                    leading: const Icon(
                      Icons.account_balance_wallet_outlined,
                      color: AppColors.pending,
                    ),
                    title: const Text(
                      'Saldar crédito',
                      style: TextStyle(color: AppColors.white),
                    ),
                    subtitle: const Text(
                      'Fiado / crédito: total o parcial + comprobante',
                      style: TextStyle(
                        color: AppColors.panelMuted,
                        fontSize: 13,
                      ),
                    ),
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      context.push('/saldar-por-pagar');
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _CashierActionCard extends StatelessWidget {
  const _CashierActionCard({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.panelCard,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              Icon(icon, color: iconColor, size: 28),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: AppColors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 17,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: AppColors.panelMuted,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: Colors.white70),
            ],
          ),
        ),
      ),
    );
  }
}

class _ScopeChip extends StatelessWidget {
  const _ScopeChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.panelChip : Colors.transparent,
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(24),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? AppColors.white : const Color(0xFFD1D1D6),
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
    this.valueColor = AppColors.white,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.panelCard,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: iconColor, size: 18),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    style: const TextStyle(
                      color: Color(0xFFE5E5EA),
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              value,
              style: TextStyle(
                color: valueColor,
                fontSize: 22,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.3,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SettleActionButton extends StatelessWidget {
  const _SettleActionButton({
    required this.label,
    required this.onTap,
  });

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.panelCard,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: AppColors.pending.withValues(alpha: 0.4),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.payments_outlined, color: AppColors.pending),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppColors.pending,
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DistributionRow extends StatelessWidget {
  const _DistributionRow({
    required this.label,
    required this.amount,
    required this.fraction,
    required this.color,
  });

  final String label;
  final String amount;
  final double fraction;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          children: [
            Text(
              label,
              style: const TextStyle(color: Color(0xFFD1D1D6), fontSize: 16),
            ),
            const Spacer(),
            Text(
              amount,
              style: const TextStyle(
                color: AppColors.white,
                fontSize: 16,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: LinearProgressIndicator(
            value: fraction.clamp(0, 1),
            minHeight: 10,
            backgroundColor: AppColors.panelTrack,
            color: color,
          ),
        ),
      ],
    );
  }
}
