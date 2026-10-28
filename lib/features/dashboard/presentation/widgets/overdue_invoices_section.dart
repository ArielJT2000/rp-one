import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../receipts/domain/income_entry.dart';
import '../../../receipts/domain/receipt_voucher.dart';
import '../../../receipts/presentation/providers/receipts_provider.dart';
import '../demo_panel_data.dart';

/// Apartado del panel: facturas vencidas (créditos + cobros).
class OverdueInvoicesSection extends ConsumerWidget {
  const OverdueInvoicesSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scope = ref.watch(financePanelScopeProvider);
    final credits = ref.watch(overdueCreditsProvider(scope));
    final collections = ref.watch(overdueCollectionsProvider(scope));
    final total = credits.length + collections.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Facturas vencidas',
                style: TextStyle(
                  color: AppColors.white,
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (total > 0)
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.expense.withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  '$total',
                  style: const TextStyle(
                    color: AppColors.expense,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        const Text(
          'Créditos y cobros cuya fecha límite ya pasó.',
          style: TextStyle(color: AppColors.panelMuted, fontSize: 14),
        ),
        const SizedBox(height: 16),
        _CategoryBlock(
          title: 'Créditos vencidos',
          emptyLabel: 'Sin créditos vencidos',
          count: credits.length,
          amountLabel: credits.isEmpty
              ? null
              : formatLempiras(
                  credits.fold<int>(0, (s, e) => s + e.remainingPayableCents),
                ),
          onHeaderTap: () => context.push('/saldar-por-pagar'),
          children: [
            for (final v in credits)
              _OverdueTile(
                title: v.supplierName,
                subtitle: _creditSubtitle(v),
                amount: formatLempiras(v.remainingPayableCents),
                daysOverdue: -(v.daysUntilDue ?? 0),
                onTap: () => context.push('/saldar-por-pagar'),
              ),
          ],
        ),
        const SizedBox(height: 14),
        _CategoryBlock(
          title: 'Cobros vencidos',
          emptyLabel: 'Sin cobros vencidos',
          count: collections.length,
          amountLabel: collections.isEmpty
              ? null
              : formatLempiras(
                  collections.fold<int>(0, (s, e) => s + e.remainingCents),
                ),
          onHeaderTap: () => context.push('/saldar-cobro'),
          children: [
            for (final c in collections)
              _OverdueTile(
                title: c.cliente,
                subtitle: _collectionSubtitle(c),
                amount: formatLempiras(c.remainingCents),
                daysOverdue: -(c.daysUntilDue ?? 0),
                onTap: () => context.push('/saldar-cobro'),
              ),
          ],
        ),
      ],
    );
  }

  static String _creditSubtitle(ReceiptVoucher v) {
    final due = DateFormat('dd/MM/yyyy').format(v.dueDate!);
    final inv = v.invoiceNumber.isEmpty ? v.product : v.invoiceNumber;
    return '${v.businessName} · $inv · Venció $due';
  }

  static String _collectionSubtitle(IncomeEntry e) {
    final due = DateFormat('dd/MM/yyyy').format(e.dueDate!);
    final inv =
        e.invoiceNumber.isEmpty ? e.description : e.invoiceNumber;
    return '${e.businessName} · $inv · Venció $due';
  }
}

class _CategoryBlock extends StatelessWidget {
  const _CategoryBlock({
    required this.title,
    required this.emptyLabel,
    required this.count,
    required this.children,
    this.amountLabel,
    this.onHeaderTap,
  });

  final String title;
  final String emptyLabel;
  final int count;
  final String? amountLabel;
  final List<Widget> children;
  final VoidCallback? onHeaderTap;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.panelCard,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: count > 0
              ? AppColors.expense.withValues(alpha: 0.45)
              : AppColors.outlineDark,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: onHeaderTap,
              borderRadius: BorderRadius.circular(10),
              child: Row(
                children: [
                  Icon(
                    count > 0
                        ? Icons.warning_amber_rounded
                        : Icons.check_circle_outline,
                    color: count > 0 ? AppColors.expense : AppColors.income,
                    size: 22,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(
                        color: AppColors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  Text(
                    count > 0 ? '$count' : '0',
                    style: TextStyle(
                      color: count > 0 ? AppColors.expense : AppColors.panelMuted,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (amountLabel != null) ...[
                    const SizedBox(width: 8),
                    Text(
                      amountLabel!,
                      style: const TextStyle(
                        color: AppColors.expense,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 10),
            if (children.isEmpty)
              Text(
                emptyLabel,
                style: const TextStyle(
                  color: AppColors.panelMuted,
                  fontSize: 13,
                ),
              )
            else
              ...children,
          ],
        ),
      ),
    );
  }
}

class _OverdueTile extends StatelessWidget {
  const _OverdueTile({
    required this.title,
    required this.subtitle,
    required this.amount,
    required this.daysOverdue,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final String amount;
  final int daysOverdue;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: const Color(0xFF2A1212),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          color: AppColors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          color: AppColors.panelMuted,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        daysOverdue == 1
                            ? '1 día de atraso'
                            : '$daysOverdue días de atraso',
                        style: const TextStyle(
                          color: AppColors.expense,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  amount,
                  style: const TextStyle(
                    color: AppColors.expense,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
