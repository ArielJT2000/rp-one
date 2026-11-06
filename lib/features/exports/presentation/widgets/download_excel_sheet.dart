import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../businesses/domain/finance_panel_scope.dart';
import '../../../inventory/data/inventory_repository.dart';
import '../../../inventory/domain/inventory_item.dart';
import '../../../receipts/presentation/providers/receipts_provider.dart';
import '../../data/file_download.dart';
import '../../data/finance_excel_exporter.dart';

/// Bottom sheet: mes + negocio + tipo → genera .xlsx y descarga/comparte.
Future<void> showDownloadExcelSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.panelCard,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => const _DownloadExcelBody(),
  );
}

class _DownloadExcelBody extends ConsumerStatefulWidget {
  const _DownloadExcelBody();

  @override
  ConsumerState<_DownloadExcelBody> createState() => _DownloadExcelBodyState();
}

class _DownloadExcelBodyState extends ConsumerState<_DownloadExcelBody> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  FinancePanelScope _scope = FinancePanelScope.all;
  ExcelExportKind _kind = ExcelExportKind.both;
  var _busy = false;

  String? get _businessId {
    switch (_scope) {
      case FinancePanelScope.all:
        return null;
      case FinancePanelScope.comidas:
        return InventoryBusinessIds.pepsi;
      case FinancePanelScope.tortilleria:
        return InventoryBusinessIds.tortilleria;
      case FinancePanelScope.sigua:
        return 'biz_sigua';
    }
  }

  Future<List<InventoryItem>> _loadInventory() async {
    final biz = _businessId;
    if (biz == null) {
      // Todos: Pepsi + Tortillería
      final repo = InventoryRepository();
      final pepsi = await repo
          .watchItems(
            companyId: AppConstants.companyDemoId,
            businessId: InventoryBusinessIds.pepsi,
          )
          .first;
      final torti = await repo
          .watchItems(
            companyId: AppConstants.companyDemoId,
            businessId: InventoryBusinessIds.tortilleria,
          )
          .first;
      return [...pepsi, ...torti];
    }
    if (!InventoryBusinessIds.isSupported(biz)) return const [];
    return InventoryRepository()
        .watchItems(companyId: AppConstants.companyDemoId, businessId: biz)
        .first;
  }

  Future<void> _export() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final expenses = ref.read(receiptsProvider);
      final incomes = ref.read(incomesProvider);
      final inventory = await _loadInventory();
      final bytes = FinanceExcelExporter.build(
        expenses: expenses,
        incomes: incomes,
        inventory: inventory,
        month: _month,
        kind: _kind,
        businessId: _businessId,
      );
      final name = FinanceExcelExporter.fileName(
        month: _month,
        businessLabel: _scope.label,
        kind: _kind,
      );

      await saveOrShareBytes(
        bytes: bytes,
        fileName: name,
        mimeType:
            'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      );

      if (mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Excel descargado')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se pudo generar el Excel: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickMonth() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _month,
      firstDate: DateTime(now.year - 3),
      lastDate: DateTime(now.year, now.month + 1, 0),
      helpText: 'Elige cualquier día del mes',
    );
    if (picked != null) {
      setState(() => _month = DateTime(picked.year, picked.month));
    }
  }

  static const _monthNames = [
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

  @override
  Widget build(BuildContext context) {
    final monthLabel = '${_monthNames[_month.month - 1]} ${_month.year}';

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        20 + MediaQuery.paddingOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.panelMuted.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Descargar Excel',
            style: TextStyle(
              color: AppColors.white,
              fontSize: 20,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Se genera en tu dispositivo (gastos, ventas e inventario). No depende de Google Sheets.',
            style: TextStyle(color: AppColors.panelMuted, fontSize: 13),
          ),
          const SizedBox(height: 18),
          _field(
            label: 'Mes',
            child: InkWell(
              onTap: _pickMonth,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: AppColors.panelChip,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        monthLabel,
                        style: const TextStyle(color: AppColors.white),
                      ),
                    ),
                    const Icon(
                      Icons.calendar_month,
                      color: AppColors.panelMuted,
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          _field(
            label: 'Negocio',
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final s in FinancePanelScope.values)
                  ChoiceChip(
                    label: Text(s.label),
                    selected: _scope == s,
                    onSelected: (_) => setState(() => _scope = s),
                    selectedColor: AppColors.brandPrimary,
                    labelStyle: TextStyle(
                      color: _scope == s
                          ? AppColors.white
                          : AppColors.panelMuted,
                    ),
                    backgroundColor: AppColors.panelChip,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _field(
            label: 'Contenido',
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final k in ExcelExportKind.values)
                  ChoiceChip(
                    label: Text(switch (k) {
                      ExcelExportKind.gastos => 'Gastos',
                      ExcelExportKind.ventas => 'Ventas',
                      ExcelExportKind.both => 'Ambos + inventario',
                    }),
                    selected: _kind == k,
                    onSelected: (_) => setState(() => _kind = k),
                    selectedColor: AppColors.brandPrimary,
                    labelStyle: TextStyle(
                      color: _kind == k
                          ? AppColors.white
                          : AppColors.panelMuted,
                    ),
                    backgroundColor: AppColors.panelChip,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          FilledButton.icon(
            onPressed: _busy ? null : _export,
            icon: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.download_outlined),
            label: Text(_busy ? 'Generando…' : 'Descargar'),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.brandPrimary,
              foregroundColor: AppColors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
          ),
        ],
      ),
    );
  }

  Widget _field({required String label, required Widget child}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: AppColors.panelMuted,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        child,
      ],
    );
  }
}
