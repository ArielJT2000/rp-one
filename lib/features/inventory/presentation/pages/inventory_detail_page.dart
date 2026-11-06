import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../authentication/presentation/providers/auth_providers.dart';
import '../../../users/domain/entities/app_role.dart';
import '../../data/inventory_sync_service.dart';
import '../../domain/inventory_item.dart';
import '../providers/inventory_providers.dart';
import 'inventory_item_form_page.dart';
import 'inventory_move_page.dart';

class InventoryDetailPage extends ConsumerStatefulWidget {
  const InventoryDetailPage({required this.itemId, super.key});

  final String itemId;

  @override
  ConsumerState<InventoryDetailPage> createState() =>
      _InventoryDetailPageState();
}

class _InventoryDetailPageState extends ConsumerState<InventoryDetailPage> {
  InventoryMoveType? _filter;

  @override
  Widget build(BuildContext context) {
    final itemId = widget.itemId;
    final item = ref.watch(inventoryItemByIdProvider(itemId));
    final movesAsync = ref.watch(inventoryMovementsProvider(itemId));
    final user = ref.watch(currentUserProvider);
    final canManage = user?.can(AppPermission.manageInventory) ?? false;
    final canAdjust = user?.can(AppPermission.adjustInventory) ?? false;
    final df = DateFormat('dd/MM/yyyy HH:mm');

    if (item == null) {
      return Scaffold(
        backgroundColor: AppColors.surfaceDark,
        appBar: AppBar(backgroundColor: Colors.transparent),
        body: const Center(
          child: Text(
            'Producto no encontrado',
            style: TextStyle(color: AppColors.panelMuted),
          ),
        ),
      );
    }

    final qty = item.quantityOnHand == item.quantityOnHand.roundToDouble()
        ? item.quantityOnHand.toInt().toString()
        : item.quantityOnHand.toStringAsFixed(2);

    return Scaffold(
      backgroundColor: AppColors.surfaceDark,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text(item.name),
        actions: [
          if (canManage)
            IconButton(
              icon: const Icon(Icons.edit_outlined),
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => InventoryItemFormPage(existing: item),
                  ),
                );
              },
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: AppColors.panelCard,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$qty ${item.unit}',
                  style: TextStyle(
                    color: item.isLowStock
                        ? AppColors.expense
                        : AppColors.white,
                    fontSize: 36,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (item.isLowStock)
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text(
                      'Bajo el mínimo configurado',
                      style: TextStyle(color: AppColors.expense),
                    ),
                  ),
                const SizedBox(height: 8),
                Text(
                  'Mínimo: ${item.reorderLevel} ${item.unit}'
                  '${item.category != null ? ' · ${item.category}' : ''}',
                  style: const TextStyle(color: AppColors.panelMuted),
                ),
              ],
            ),
          ),
          if (canManage) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => InventoryMovePage(
                            type: InventoryMoveType.inbound,
                            preselectedItemId: item.id,
                          ),
                        ),
                      );
                    },
                    icon: const Icon(Icons.add),
                    label: const Text('Entrada'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => InventoryMovePage(
                            type: InventoryMoveType.outbound,
                            preselectedItemId: item.id,
                          ),
                        ),
                      );
                    },
                    icon: const Icon(Icons.remove),
                    label: const Text('Salida'),
                  ),
                ),
              ],
            ),
            if (canAdjust) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => InventoryMovePage(
                        type: InventoryMoveType.adjust,
                        preselectedItemId: item.id,
                      ),
                    ),
                  );
                },
                icon: const Icon(Icons.tune),
                label: const Text('Ajuste (admin)'),
              ),
            ],
            const SizedBox(height: 10),
            TextButton(
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Archivar producto'),
                    content: const Text(
                      'Dejará de verse en el listado. El historial se conserva.',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('Cancelar'),
                      ),
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('Archivar'),
                      ),
                    ],
                  ),
                );
                if (ok != true) return;
                final businessId = ref.read(inventoryBusinessIdProvider);
                await ref
                    .read(inventoryRepositoryProvider)
                    .updateItemMeta(
                      companyId: AppConstants.companyDemoId,
                      businessId: businessId,
                      itemId: item.id,
                      active: false,
                    );
                await InventorySyncService().syncItem(
                  businessId: businessId,
                  item: item.copyWith(active: false, updatedAt: DateTime.now()),
                );
                if (context.mounted) Navigator.of(context).pop();
              },
              child: const Text(
                'Archivar producto',
                style: TextStyle(color: AppColors.expense),
              ),
            ),
          ],
          const SizedBox(height: 22),
          const Text(
            'Movimientos',
            style: TextStyle(
              color: AppColors.white,
              fontWeight: FontWeight.w700,
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 10),
          _DetailMoveFilter(
            selected: _filter,
            onChanged: (v) => setState(() => _filter = v),
          ),
          const SizedBox(height: 10),
          movesAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) =>
                Text('$e', style: const TextStyle(color: AppColors.expense)),
            data: (moves) {
              final filtered = _filter == null
                  ? moves
                  : moves.where((m) => m.type == _filter).toList();
              if (filtered.isEmpty) {
                return const Text(
                  'Sin movimientos con este filtro.',
                  style: TextStyle(color: AppColors.panelMuted),
                );
              }
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  headingRowColor: WidgetStateProperty.all(AppColors.panelChip),
                  columnSpacing: 16,
                  columns: const [
                    DataColumn(
                      label: Text(
                        'Fecha',
                        style: TextStyle(color: AppColors.white),
                      ),
                    ),
                    DataColumn(
                      label: Text(
                        'Tipo',
                        style: TextStyle(color: AppColors.white),
                      ),
                    ),
                    DataColumn(
                      label: Text(
                        'Cant.',
                        style: TextStyle(color: AppColors.white),
                      ),
                      numeric: true,
                    ),
                    DataColumn(
                      label: Text(
                        'Motivo',
                        style: TextStyle(color: AppColors.white),
                      ),
                    ),
                    DataColumn(
                      label: Text(
                        'Usuario',
                        style: TextStyle(color: AppColors.white),
                      ),
                    ),
                  ],
                  rows: [
                    for (final m in filtered)
                      DataRow(
                        cells: [
                          DataCell(
                            Text(
                              df.format(m.createdAt),
                              style: const TextStyle(
                                color: AppColors.panelMuted,
                              ),
                            ),
                          ),
                          DataCell(
                            Text(
                              m.type.labelEs,
                              style: TextStyle(
                                color: m.type == InventoryMoveType.inbound
                                    ? AppColors.income
                                    : m.type == InventoryMoveType.outbound
                                    ? AppColors.expense
                                    : AppColors.pending,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          DataCell(
                            Text(
                              '${_fmt(m.quantity)} ${item.unit}',
                              style: const TextStyle(color: AppColors.white),
                            ),
                          ),
                          DataCell(
                            Text(
                              m.reason + (m.note != null ? ' — ${m.note}' : ''),
                              style: const TextStyle(
                                color: AppColors.panelMuted,
                              ),
                            ),
                          ),
                          DataCell(
                            Text(
                              m.createdByName ?? '',
                              style: const TextStyle(
                                color: AppColors.panelMuted,
                              ),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  String _fmt(double n) =>
      n == n.roundToDouble() ? n.toInt().toString() : n.toStringAsFixed(2);
}

class _DetailMoveFilter extends StatelessWidget {
  const _DetailMoveFilter({required this.selected, required this.onChanged});

  final InventoryMoveType? selected;
  final ValueChanged<InventoryMoveType?> onChanged;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final entry in <(String, InventoryMoveType?)>[
            ('Todos', null),
            ('Entradas', InventoryMoveType.inbound),
            ('Salidas', InventoryMoveType.outbound),
            ('Ajustes', InventoryMoveType.adjust),
          ]) ...[
            FilterChip(
              label: Text(entry.$1),
              selected: selected == entry.$2,
              onSelected: (_) => onChanged(entry.$2),
              selectedColor: AppColors.brandPrimary,
              checkmarkColor: AppColors.white,
              labelStyle: TextStyle(
                color: selected == entry.$2
                    ? AppColors.white
                    : AppColors.panelMuted,
              ),
              backgroundColor: AppColors.panelChip,
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }
}
