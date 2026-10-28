import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../app/theme/app_colors.dart';
import '../../domain/receipt_voucher.dart';
import '../providers/receipts_provider.dart';

/// Recordatorios de créditos por vencer / vencidos (panel).
class CreditDueBanner extends ConsumerWidget {
  const CreditDueBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final due = ref.watch(creditDueRemindersProvider);
    if (due.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final v in due) ...[
          _ReminderTile(voucher: v),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _ReminderTile extends StatelessWidget {
  const _ReminderTile({required this.voucher});

  final ReceiptVoucher voucher;

  @override
  Widget build(BuildContext context) {
    final days = voucher.daysUntilDue ?? 0;
    final dateLabel = DateFormat('dd/MM/yyyy').format(voucher.dueDate!);
    final overdue = days < 0;
    final title = overdue
        ? 'Crédito vencido'
        : days == 0
            ? 'Crédito vence hoy'
            : 'Crédito por vencer';
    final body = overdue
        ? 'Tiene un crédito por pagar que venció el $dateLabel'
            ' (${voucher.supplierName}).'
        : 'Tiene un crédito por pagar que se vencerá el $dateLabel'
            ' (${voucher.supplierName}).';

    return Material(
      color: overdue
          ? const Color(0xFF3A1515)
          : const Color(0xFF3A2A12),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: () => context.push('/saldar-por-pagar'),
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                overdue ? Icons.warning_amber_rounded : Icons.notifications_active_outlined,
                color: overdue ? AppColors.expense : AppColors.pending,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: overdue ? AppColors.expense : AppColors.pending,
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      body,
                      style: const TextStyle(
                        color: AppColors.white,
                        fontSize: 13,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Muestra un diálogo de recordatorio al abrir el panel (una vez por sesión).
class CreditDueReminderHost extends ConsumerStatefulWidget {
  const CreditDueReminderHost({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<CreditDueReminderHost> createState() =>
      _CreditDueReminderHostState();
}

class _CreditDueReminderHostState extends ConsumerState<CreditDueReminderHost> {
  static bool _shownThisSession = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeShow());
  }

  Future<void> _maybeShow() async {
    if (!mounted || _shownThisSession) return;
    final due = ref.read(creditDueRemindersProvider);
    if (due.isEmpty) return;
    _shownThisSession = true;

    final first = due.first;
    final days = first.daysUntilDue ?? 0;
    final dateLabel = DateFormat('dd/MM/yyyy').format(first.dueDate!);
    final msg = days < 0
        ? 'Tiene un crédito por pagar que venció el $dateLabel.'
        : 'Tiene un crédito por pagar que se vencerá el $dateLabel.';

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.panelCard,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        icon: Icon(
          days < 0 ? Icons.warning_amber_rounded : Icons.notifications_active,
          color: days < 0 ? AppColors.expense : AppColors.pending,
          size: 40,
        ),
        title: Text(
          days < 0 ? 'Crédito vencido' : 'Recordatorio de crédito',
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: AppColors.white,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: Text(
          due.length == 1
              ? msg
              : '$msg\n\nHay ${due.length} créditos por atender.',
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.panelMuted),
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Más tarde'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              context.push('/saldar-por-pagar');
            },
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.panelChip,
              foregroundColor: AppColors.white,
            ),
            child: const Text('Ver créditos'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
