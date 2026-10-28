import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../core/widgets/panel_nav.dart';
import '../../../authentication/presentation/providers/auth_providers.dart';
import '../../../dashboard/presentation/demo_panel_data.dart';
import '../../../dashboard/presentation/panel_background.dart';
import '../../../users/domain/entities/app_role.dart';
import '../../domain/receipt_category.dart';
import '../../domain/receipt_voucher.dart';
import '../providers/receipts_provider.dart';
import '../widgets/receipt_thumbnail.dart';

/// Listado de comprobantes para roles con [AppPermission.viewReceipts].
class ReceiptsListPage extends ConsumerStatefulWidget {
  const ReceiptsListPage({super.key});

  @override
  ConsumerState<ReceiptsListPage> createState() => _ReceiptsListPageState();
}

class _ReceiptsListPageState extends ConsumerState<ReceiptsListPage> {
  ReceiptCategory? _filter;
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final canView = user?.can(AppPermission.viewReceipts) ?? false;
    final all = ref.watch(receiptsProvider);
    final sorted = ref
        .read(receiptsProvider.notifier)
        .sortedNewestFirst(category: _filter);

    final filtered = _query.trim().isEmpty
        ? sorted
        : sorted.where((r) {
            final q = _query.toLowerCase();
            return r.supplierName.toLowerCase().contains(q) ||
                r.invoiceNumber.toLowerCase().contains(q) ||
                r.businessName.toLowerCase().contains(q) ||
                r.category.labelEs.toLowerCase().contains(q);
          }).toList();

    return DecoratedBox(
      decoration: PanelBackground.decoration,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: !canView
              ? const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: EdgeInsets.fromLTRB(4, 4, 8, 0),
                      child: PanelBackButton(),
                    ),
                    Expanded(
                      child: Center(
                        child: Padding(
                          padding: EdgeInsets.all(24),
                          child: Text(
                            'Tu rol no puede ver el historial de comprobantes.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: AppColors.panelMuted),
                          ),
                        ),
                      ),
                    ),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Padding(
                      padding: EdgeInsets.fromLTRB(4, 4, 8, 0),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: PanelBackButton(),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Comprobantes',
                            style: TextStyle(
                              color: AppColors.white,
                              fontSize: 24,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${all.length} registrados · Toca uno para ver datos e imagen',
                            style: const TextStyle(color: AppColors.panelMuted),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            onChanged: (v) => setState(() => _query = v),
                            style: const TextStyle(color: AppColors.white),
                            decoration: InputDecoration(
                              hintText: 'Buscar factura, proveedor o negocio',
                              hintStyle:
                                  const TextStyle(color: AppColors.panelMuted),
                              prefixIcon: const Icon(
                                Icons.search,
                                color: AppColors.panelMuted,
                              ),
                              filled: true,
                              fillColor: AppColors.panelCard,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                                borderSide: BorderSide.none,
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          SizedBox(
                            height: 40,
                            child: ListView(
                              scrollDirection: Axis.horizontal,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(right: 8),
                                  child: FilterChip(
                                    label: const Text('Todos'),
                                    selected: _filter == null,
                                    onSelected: (_) =>
                                        setState(() => _filter = null),
                                  ),
                                ),
                                for (final cat in ReceiptCategory.values)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 8),
                                    child: FilterChip(
                                      label: Text(cat.labelEs),
                                      selected: _filter == cat,
                                      onSelected: (_) =>
                                          setState(() => _filter = cat),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: filtered.isEmpty
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(32),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.receipt_long_outlined,
                                      size: 56,
                                      color: AppColors.panelMuted,
                                    ),
                                    const SizedBox(height: 12),
                                    const Text(
                                      'No hay comprobantes con ese filtro',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        color: AppColors.panelMuted,
                                      ),
                                    ),
                                    const SizedBox(height: 16),
                                    if (user?.can(
                                          AppPermission.createExpense,
                                        ) ??
                                        false)
                                      FilledButton.icon(
                                        onPressed: () =>
                                            context.push('/comprobante'),
                                        icon: const Icon(Icons.add),
                                        label: const Text('Registrar gasto'),
                                      ),
                                  ],
                                ),
                              ),
                            )
                          : ListView.separated(
                              padding:
                                  const EdgeInsets.fromLTRB(16, 8, 16, 100),
                              itemCount: filtered.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 10),
                              itemBuilder: (context, index) {
                                final receipt = filtered[index];
                                return _ReceiptCard(
                                  receipt: receipt,
                                  onTap: () => context.push(
                                    '/comprobantes/${receipt.id}',
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _ReceiptCard extends StatelessWidget {
  const _ReceiptCard({required this.receipt, required this.onTap});

  final ReceiptVoucher receipt;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final date = DateFormat('dd/MM/yyyy').format(receipt.invoiceDate);

    return Material(
      color: AppColors.panelCard,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              ReceiptThumbnail(receipt: receipt, size: 72),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      receipt.supplierName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${receipt.businessName} · ${receipt.area.labelEs} · '
                      '${receipt.category.labelEs}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.panelMuted,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      receipt.product.isNotEmpty
                          ? '${receipt.product} · $date'
                          : 'Factura ${receipt.invoiceNumber} · $date',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFFD1D1D6),
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      formatLempiras(receipt.totalCents),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        color: AppColors.expense,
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
