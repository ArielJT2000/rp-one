import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../authentication/presentation/providers/auth_providers.dart';
import '../../../users/domain/entities/app_role.dart';
import '../../data/inventory_sync_service.dart';
import '../../domain/inventory_item.dart';
import '../providers/inventory_providers.dart';
import 'inventory_item_form_page.dart';
import 'inventory_move_page.dart';

/// Hub de inventario: Pepsi | Tortillería + tabla de movimientos / productos.
class InventoryPage extends ConsumerStatefulWidget {
  const InventoryPage({super.key});

  @override
  ConsumerState<InventoryPage> createState() => _InventoryPageState();
}

class _InventoryPageState extends ConsumerState<InventoryPage> {
  bool _pulling = false;

  Future<void> _pullFromSheets() async {
    if (_pulling) return;
    setState(() => _pulling = true);
    final businessId = ref.read(inventoryBusinessIdProvider);
    final result = await InventorySyncService().importFromSheet(
      businessId: businessId,
    );
    if (!mounted) return;
    setState(() => _pulling = false);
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
    final canView = user?.can(AppPermission.viewInventory) ?? false;
    final canManage = user?.can(AppPermission.manageInventory) ?? false;
    final canPullSheets =
        user != null &&
        (user.role == AppRole.admin || user.role == AppRole.superAdmin);
    final businessId = ref.watch(inventoryBusinessIdProvider);
    final hubTab = ref.watch(inventoryHubTabProvider);
    final itemsAsync = ref.watch(inventoryItemsProvider);
    final movesAsync = ref.watch(inventoryAllMovementsProvider);
    final filter = ref.watch(inventoryMoveFilterProvider);
    final tortilleria = InventoryBusinessIds.isTortilleria(businessId);
    final df = DateFormat('dd/MM/yyyy');

    if (!canView) {
      return const Center(
        child: Text(
          'No tienes acceso al inventario.',
          style: TextStyle(color: AppColors.panelMuted),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: canManage
          ? FloatingActionButton(
              onPressed: () => _openFabSheet(context, tortilleria: tortilleria),
              backgroundColor: AppColors.panelChip,
              foregroundColor: AppColors.white,
              child: const Icon(Icons.add),
            )
          : null,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 88),
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Inventario',
                  style: TextStyle(
                    color: AppColors.white,
                    fontSize: 32,
                    fontWeight: FontWeight.w700,
                    height: 1.1,
                  ),
                ),
              ),
              if (canPullSheets)
                IconButton(
                  tooltip: 'Actualizar desde Sheets',
                  onPressed: _pulling ? null : _pullFromSheets,
                  icon: _pulling
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(
                          Icons.cloud_download_outlined,
                          color: AppColors.white,
                        ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            tortilleria
                ? 'Insumos de producción (maseca, agua, bolsas…)'
                : 'Insumos y productos del menú (pollo, bebidas…)',
            style: const TextStyle(color: AppColors.panelMuted),
          ),
          const SizedBox(height: 6),
          const Text(
            'En Sheets: una sola pestaña «Inventario» por negocio '
            '(Pepsi / Tortillería). Los movimientos se ven aquí en la app. '
            'Sigua no usa inventario.',
            style: TextStyle(color: AppColors.panelMuted, fontSize: 13),
          ),
          const SizedBox(height: 16),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final id in InventoryBusinessIds.supported) ...[
                  ChoiceChip(
                    label: Text(InventoryBusinessIds.label(id)),
                    selected: businessId == id,
                    onSelected: (_) => ref
                        .read(inventoryBusinessIdProvider.notifier)
                        .select(id),
                    selectedColor: AppColors.brandPrimary,
                    labelStyle: TextStyle(
                      color: businessId == id
                          ? AppColors.white
                          : AppColors.panelMuted,
                    ),
                    backgroundColor: AppColors.panelChip,
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              ChoiceChip(
                label: const Text('Movimientos'),
                selected: hubTab == InventoryHubTab.movements,
                onSelected: (_) => ref
                    .read(inventoryHubTabProvider.notifier)
                    .select(InventoryHubTab.movements),
                selectedColor: AppColors.brandPrimary,
                labelStyle: TextStyle(
                  color: hubTab == InventoryHubTab.movements
                      ? AppColors.white
                      : AppColors.panelMuted,
                ),
                backgroundColor: AppColors.panelChip,
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                label: const Text('Productos'),
                selected: hubTab == InventoryHubTab.products,
                onSelected: (_) => ref
                    .read(inventoryHubTabProvider.notifier)
                    .select(InventoryHubTab.products),
                selectedColor: AppColors.brandPrimary,
                labelStyle: TextStyle(
                  color: hubTab == InventoryHubTab.products
                      ? AppColors.white
                      : AppColors.panelMuted,
                ),
                backgroundColor: AppColors.panelChip,
              ),
            ],
          ),
          if (hubTab == InventoryHubTab.movements) ...[
            const SizedBox(height: 14),
            SingleChildScrollView(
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
                      selected: filter == entry.$2,
                      onSelected: (_) => ref
                          .read(inventoryMoveFilterProvider.notifier)
                          .select(entry.$2),
                      selectedColor: AppColors.brandPrimary,
                      checkmarkColor: AppColors.white,
                      labelStyle: TextStyle(
                        color: filter == entry.$2
                            ? AppColors.white
                            : AppColors.panelMuted,
                      ),
                      backgroundColor: AppColors.panelChip,
                    ),
                    const SizedBox(width: 8),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
            movesAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.only(top: 40),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (e, _) => Text(
                'Error al cargar: $e',
                style: const TextStyle(color: AppColors.expense),
              ),
              data: (moves) {
                final items =
                    itemsAsync.asData?.value ?? const <InventoryItem>[];
                final nameById = {for (final i in items) i.id: i.name};
                final unitById = {for (final i in items) i.id: i.unit};
                final filtered = filter == null
                    ? moves
                    : moves.where((m) => m.type == filter).toList();
                if (filtered.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.only(top: 32),
                    child: Text(
                      'Sin movimientos con este filtro.',
                      style: TextStyle(color: AppColors.panelMuted),
                      textAlign: TextAlign.center,
                    ),
                  );
                }
                return _MovementsTable(
                  moves: filtered,
                  dateFmt: df,
                  productName: (m) =>
                      m.productName ?? nameById[m.itemId] ?? '—',
                  unitOf: (m) => m.unit ?? unitById[m.itemId] ?? '',
                  onRowTap: (m) => context.push('/inventario/${m.itemId}'),
                );
              },
            ),
          ] else ...[
            const SizedBox(height: 18),
            itemsAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.only(top: 40),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (e, _) => Text(
                'Error al cargar: $e',
                style: const TextStyle(color: AppColors.expense),
              ),
              data: (items) {
                if (items.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.only(top: 32),
                    child: Column(
                      children: [
                        const Text(
                          'Sin productos aún',
                          style: TextStyle(
                            color: AppColors.white,
                            fontWeight: FontWeight.w600,
                            fontSize: 16,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          canManage
                              ? 'Toca + para agregar el primero.'
                              : 'Espera a que un admin cargue el catálogo.',
                          style: const TextStyle(color: AppColors.panelMuted),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  );
                }
                return Column(
                  children: [
                    for (final item in items) ...[
                      _ItemTile(
                        item: item,
                        onTap: () => context.push('/inventario/${item.id}'),
                      ),
                      const SizedBox(height: 10),
                    ],
                  ],
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  void _openFabSheet(BuildContext context, {required bool tortilleria}) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.panelCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: const Icon(
                    Icons.add_box_outlined,
                    color: AppColors.income,
                  ),
                  title: const Text(
                    'Entrada',
                    style: TextStyle(color: AppColors.white),
                  ),
                  subtitle: Text(
                    tortilleria
                        ? 'Compra o recepción de insumos'
                        : 'Compra / ingreso',
                    style: const TextStyle(color: AppColors.panelMuted),
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const InventoryMovePage(
                          type: InventoryMoveType.inbound,
                        ),
                      ),
                    );
                  },
                ),
                ListTile(
                  leading: const Icon(
                    Icons.outbox_outlined,
                    color: AppColors.expense,
                  ),
                  title: Text(
                    tortilleria ? 'Salida / producción' : 'Salida / uso',
                    style: const TextStyle(color: AppColors.white),
                  ),
                  subtitle: Text(
                    tortilleria
                        ? 'Consumo de producción'
                        : 'Uso cocina, merma u otro',
                    style: const TextStyle(color: AppColors.panelMuted),
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const InventoryMovePage(
                          type: InventoryMoveType.outbound,
                        ),
                      ),
                    );
                  },
                ),
                ListTile(
                  leading: const Icon(
                    Icons.playlist_add,
                    color: AppColors.actionBlue,
                  ),
                  title: const Text(
                    'Nuevo producto',
                    style: TextStyle(color: AppColors.white),
                  ),
                  subtitle: const Text(
                    'Agregar al catálogo',
                    style: TextStyle(color: AppColors.panelMuted),
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const InventoryItemFormPage(),
                      ),
                    );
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

class _MovementsTable extends StatelessWidget {
  const _MovementsTable({
    required this.moves,
    required this.dateFmt,
    required this.productName,
    required this.unitOf,
    required this.onRowTap,
  });

  final List<InventoryMovement> moves;
  final DateFormat dateFmt;
  final String Function(InventoryMovement) productName;
  final String Function(InventoryMovement) unitOf;
  final void Function(InventoryMovement) onRowTap;

  String _fmt(double n) =>
      n == n.roundToDouble() ? n.toInt().toString() : n.toStringAsFixed(2);

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.panelCard,
        borderRadius: BorderRadius.circular(12),
      ),
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: MediaQuery.sizeOf(context).width - 40,
          ),
          child: DataTable(
            headingRowColor: WidgetStateProperty.all(AppColors.panelChip),
            dataRowMinHeight: 44,
            dataRowMaxHeight: 56,
            columnSpacing: 18,
            horizontalMargin: 12,
            columns: const [
              DataColumn(
                label: Text('Fecha', style: TextStyle(color: AppColors.white)),
              ),
              DataColumn(
                label: Text(
                  'Producto',
                  style: TextStyle(color: AppColors.white),
                ),
              ),
              DataColumn(
                label: Text('Tipo', style: TextStyle(color: AppColors.white)),
              ),
              DataColumn(
                label: Text(
                  'Cantidad',
                  style: TextStyle(color: AppColors.white),
                ),
                numeric: true,
              ),
              DataColumn(
                label: Text('Unidad', style: TextStyle(color: AppColors.white)),
              ),
              DataColumn(
                label: Text('Motivo', style: TextStyle(color: AppColors.white)),
              ),
              DataColumn(
                label: Text('Nota', style: TextStyle(color: AppColors.white)),
              ),
              DataColumn(
                label: Text('Stock', style: TextStyle(color: AppColors.white)),
                numeric: true,
              ),
              DataColumn(
                label: Text(
                  'Usuario',
                  style: TextStyle(color: AppColors.white),
                ),
              ),
            ],
            rows: [
              for (final m in moves)
                DataRow(
                  onSelectChanged: (_) => onRowTap(m),
                  cells: [
                    DataCell(
                      Text(
                        dateFmt.format(m.createdAt),
                        style: const TextStyle(color: AppColors.panelMuted),
                      ),
                    ),
                    DataCell(
                      Text(
                        productName(m),
                        style: const TextStyle(color: AppColors.white),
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
                        _fmt(m.quantity),
                        style: const TextStyle(color: AppColors.white),
                      ),
                    ),
                    DataCell(
                      Text(
                        unitOf(m),
                        style: const TextStyle(color: AppColors.panelMuted),
                      ),
                    ),
                    DataCell(
                      Text(
                        m.reason,
                        style: const TextStyle(color: AppColors.panelMuted),
                      ),
                    ),
                    DataCell(
                      Text(
                        m.note ?? '',
                        style: const TextStyle(color: AppColors.panelMuted),
                      ),
                    ),
                    DataCell(
                      Text(
                        m.resultingQty != null ? _fmt(m.resultingQty!) : '',
                        style: const TextStyle(color: AppColors.white),
                      ),
                    ),
                    DataCell(
                      Text(
                        m.createdByName ?? '',
                        style: const TextStyle(color: AppColors.panelMuted),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ItemTile extends StatelessWidget {
  const _ItemTile({required this.item, required this.onTap});

  final InventoryItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final qty = item.quantityOnHand == item.quantityOnHand.roundToDouble()
        ? item.quantityOnHand.toInt().toString()
        : item.quantityOnHand.toStringAsFixed(2);

    return Material(
      color: AppColors.panelCard,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.name,
                      style: const TextStyle(
                        color: AppColors.white,
                        fontWeight: FontWeight.w600,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      item.category ?? item.unit,
                      style: const TextStyle(
                        color: AppColors.panelMuted,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '$qty ${item.unit}',
                    style: TextStyle(
                      color: item.isLowStock
                          ? AppColors.expense
                          : AppColors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                    ),
                  ),
                  if (item.isLowStock) ...[
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.expense.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Text(
                        'Bajo mínimo',
                        style: TextStyle(
                          color: AppColors.expense,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(width: 8),
              const Icon(Icons.chevron_right, color: AppColors.panelMuted),
            ],
          ),
        ),
      ),
    );
  }
}
