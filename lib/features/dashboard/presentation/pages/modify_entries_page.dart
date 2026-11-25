import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../core/widgets/panel_nav.dart';
import '../../../authentication/presentation/providers/auth_providers.dart';
import '../../../receipts/data/receipt_sync_service.dart';
import '../../../receipts/presentation/providers/receipts_provider.dart';
import '../../../users/domain/entities/app_role.dart';
import '../demo_panel_data.dart';
import '../panel_background.dart';

/// Lista de ingresos/gastos de los últimos 30 días para corregir o anular.
class ModifyEntriesPage extends ConsumerStatefulWidget {
  const ModifyEntriesPage({super.key});

  @override
  ConsumerState<ModifyEntriesPage> createState() => _ModifyEntriesPageState();
}

class _ModifyEntriesPageState extends ConsumerState<ModifyEntriesPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  bool _pulling = false;
  bool _pushing = false;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _pullFromSheets() async {
    if (_pulling || _pushing) return;
    setState(() => _pulling = true);
    final result = await ReceiptSyncService().pullFromSheets();
    if (!mounted) return;
    setState(() => _pulling = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(result.message ?? (result.ok ? 'Listo' : 'Error')),
        backgroundColor: result.ok ? null : AppColors.expense,
      ),
    );
  }

  Future<void> _pushIncomesToSheets() async {
    if (_pulling || _pushing) return;
    setState(() => _pushing = true);
    final incomes = ref.read(editableIncomesProvider);
    final result = await ReceiptSyncService().pushIncomesToSheets(incomes);
    if (!mounted) return;
    setState(() => _pushing = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(result.message ?? (result.ok ? 'Listo' : 'Error')),
        backgroundColor: result.ok ? null : AppColors.expense,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final canEdit = user?.can(AppPermission.editFinanceEntries) ?? false;
    final canPullSheets =
        user != null &&
        (user.role == AppRole.admin || user.role == AppRole.superAdmin);
    final incomes = ref.watch(editableIncomesProvider);
    final expenses = ref.watch(editableExpensesProvider);
    final dateFmt = DateFormat('dd/MM/yyyy');

    return DecoratedBox(
      decoration: PanelBackground.decoration,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 20, 0),
                child: Row(
                  children: [
                    const PanelBackButton(),
                    const Expanded(
                      child: Text(
                        'Modificar datos',
                        style: TextStyle(
                          color: AppColors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (canPullSheets) ...[
                      IconButton(
                        tooltip: 'Reenviar ingresos a Sheets',
                        onPressed: (_pulling || _pushing)
                            ? null
                            : _pushIncomesToSheets,
                        icon: _pushing
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(
                                Icons.cloud_upload_outlined,
                                color: AppColors.white,
                              ),
                      ),
                      IconButton(
                        tooltip: 'Actualizar desde Sheets',
                        onPressed: (_pulling || _pushing)
                            ? null
                            : _pullFromSheets,
                        icon: _pulling
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(
                                Icons.cloud_download_outlined,
                                color: AppColors.white,
                              ),
                      ),
                    ],
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                child: Text(
                  user != null &&
                          (user.role == AppRole.admin ||
                              user.role == AppRole.superAdmin)
                      ? 'Admin: corrige o anula. Subir = app→Sheets '
                            '(«Mes Año ventas»). Bajar = Sheets→app.'
                      : 'Corrige o anula tus registros de los últimos '
                            '$kFinanceEditWindowDays días.',
                  style: const TextStyle(
                    color: AppColors.panelMuted,
                    fontSize: 14,
                  ),
                ),
              ),
              if (!canEdit)
                const Expanded(
                  child: Center(
                    child: Text(
                      'Tu rol no puede modificar registros.',
                      style: TextStyle(color: AppColors.panelMuted),
                    ),
                  ),
                )
              else ...[
                TabBar(
                  controller: _tabs,
                  indicatorColor: AppColors.brandPrimary,
                  labelColor: AppColors.white,
                  unselectedLabelColor: AppColors.panelMuted,
                  tabs: [
                    Tab(text: 'Ingresos (${incomes.length})'),
                    Tab(text: 'Gastos (${expenses.length})'),
                  ],
                ),
                Expanded(
                  child: TabBarView(
                    controller: _tabs,
                    children: [
                      _EntryList(
                        emptyLabel: 'No hay ingresos editables.',
                        itemCount: incomes.length,
                        itemBuilder: (context, index) {
                          final i = incomes[index];
                          return _EntryTile(
                            title: i.cliente,
                            subtitle:
                                '${i.businessName} · ${dateFmt.format(i.invoiceDate)}'
                                '${i.invoiceNumber.isEmpty ? '' : ' · ${i.invoiceNumber}'}',
                            amount: formatLempiras(i.totalCents),
                            amountColor: AppColors.income,
                            byLabel: i.createdByName,
                            onTap: () =>
                                context.push('/modificar-ingreso/${i.id}'),
                          );
                        },
                      ),
                      _EntryList(
                        emptyLabel: 'No hay gastos editables.',
                        itemCount: expenses.length,
                        itemBuilder: (context, index) {
                          final e = expenses[index];
                          return _EntryTile(
                            title: e.supplierName,
                            subtitle:
                                '${e.businessName} · ${dateFmt.format(e.invoiceDate)}'
                                '${e.invoiceNumber.isEmpty ? '' : ' · ${e.invoiceNumber}'}',
                            amount: formatLempiras(e.totalCents),
                            amountColor: AppColors.expense,
                            byLabel: e.createdByName,
                            onTap: () =>
                                context.push('/modificar-gasto/${e.id}'),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _EntryList extends StatelessWidget {
  const _EntryList({
    required this.emptyLabel,
    required this.itemCount,
    required this.itemBuilder,
  });

  final String emptyLabel;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;

  @override
  Widget build(BuildContext context) {
    if (itemCount == 0) {
      return Center(
        child: Text(
          emptyLabel,
          style: const TextStyle(color: AppColors.panelMuted),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      itemCount: itemCount,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: itemBuilder,
    );
  }
}

class _EntryTile extends StatelessWidget {
  const _EntryTile({
    required this.title,
    required this.subtitle,
    required this.amount,
    required this.amountColor,
    required this.onTap,
    this.byLabel,
  });

  final String title;
  final String subtitle;
  final String amount;
  final Color amountColor;
  final VoidCallback onTap;
  final String? byLabel;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.panelCard,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title.isEmpty ? '(Sin nombre)' : title,
                      style: const TextStyle(
                        color: AppColors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: AppColors.panelMuted,
                        fontSize: 13,
                      ),
                    ),
                    if (byLabel != null && byLabel!.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        'Por $byLabel',
                        style: const TextStyle(
                          color: AppColors.panelMuted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Text(
                amount,
                style: TextStyle(
                  color: amountColor,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 6),
              const Icon(Icons.chevron_right, color: AppColors.panelMuted),
            ],
          ),
        ),
      ),
    );
  }
}
