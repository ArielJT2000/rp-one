import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../authentication/presentation/providers/auth_providers.dart';
import '../../../users/domain/entities/app_role.dart';
import '../../data/inventory_sync_service.dart';
import '../../domain/inventory_item.dart';
import '../providers/inventory_providers.dart';

class InventoryMovePage extends ConsumerStatefulWidget {
  const InventoryMovePage({
    required this.type,
    this.preselectedItemId,
    super.key,
  });

  final InventoryMoveType type;
  final String? preselectedItemId;

  @override
  ConsumerState<InventoryMovePage> createState() => _InventoryMovePageState();
}

class _InventoryMovePageState extends ConsumerState<InventoryMovePage> {
  String? _itemId;
  late String _reason;
  final _qtyCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  var _busy = false;

  @override
  void initState() {
    super.initState();
    _itemId = widget.preselectedItemId;
    _reason = InventoryReasons.forType(widget.type, tortilleria: false).first;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final biz = ref.read(inventoryBusinessIdProvider);
      final reasons = InventoryReasons.forType(
        widget.type,
        tortilleria: InventoryBusinessIds.isTortilleria(biz),
      );
      setState(() => _reason = reasons.first);
    });
  }

  @override
  void dispose() {
    _qtyCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final user = ref.read(currentUserProvider);
    final canManage = user?.can(AppPermission.manageInventory) ?? false;
    final canAdjust = user?.can(AppPermission.adjustInventory) ?? false;
    if (widget.type == InventoryMoveType.adjust && !canAdjust) {
      _toast('Solo admin puede ajustar stock libremente.');
      return;
    }
    if (!canManage) {
      _toast('Sin permiso para movimientos.');
      return;
    }
    final itemId = _itemId;
    if (itemId == null) {
      _toast('Selecciona un producto.');
      return;
    }
    final qty = double.tryParse(_qtyCtrl.text.replaceAll(',', '.'));
    if (qty == null || qty <= 0) {
      _toast('Ingresa una cantidad válida.');
      return;
    }

    setState(() => _busy = true);
    try {
      final repo = ref.read(inventoryRepositoryProvider);
      final businessId = ref.read(inventoryBusinessIdProvider);
      final actor = ref.read(inventoryActorProvider);
      final note = _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim();
      final result = await repo.applyMovement(
        companyId: AppConstants.companyDemoId,
        businessId: businessId,
        itemId: itemId,
        type: widget.type,
        quantity: qty,
        reason: _reason,
        createdByUid: actor.$1,
        createdByName: actor.$2,
        note: note,
        allowNegative: canAdjust && widget.type == InventoryMoveType.adjust,
      );
      unawaited(
        InventorySyncService().syncItem(
          businessId: businessId,
          item: result.item,
          movementId: result.movementId,
          moveType: widget.type,
          moveQuantity: result.moveQuantity,
          reason: _reason,
          note: note,
          userLabel: actor.$2 ?? actor.$1,
        ),
      );
      if (mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${widget.type.labelEs} registrada. Sheet: ${InventoryBusinessIds.label(businessId)} → Inventario',
            ),
          ),
        );
      }
    } catch (e) {
      _toast(e.toString().replaceFirst('Bad state: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final items = ref.watch(inventoryItemsProvider).asData?.value ?? const [];
    final businessId = ref.watch(inventoryBusinessIdProvider);
    final tortilleria = InventoryBusinessIds.isTortilleria(businessId);
    final reasons = InventoryReasons.forType(
      widget.type,
      tortilleria: tortilleria,
    );
    final title = switch (widget.type) {
      InventoryMoveType.inbound => 'Entrada',
      InventoryMoveType.outbound =>
        tortilleria ? 'Salida / producción' : 'Salida',
      InventoryMoveType.adjust => 'Ajuste de stock',
    };
    final qtyLabel = widget.type == InventoryMoveType.adjust
        ? 'Nuevo stock (cantidad absoluta)'
        : 'Cantidad';

    return Scaffold(
      backgroundColor: AppColors.surfaceDark,
      appBar: AppBar(backgroundColor: Colors.transparent, title: Text(title)),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            'Producto',
            style: TextStyle(color: AppColors.panelMuted, fontSize: 12),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            // ignore: deprecated_member_use
            value: _itemId != null && items.any((e) => e.id == _itemId)
                ? _itemId
                : null,
            dropdownColor: AppColors.panelCard,
            decoration: _dec(),
            hint: const Text(
              'Selecciona…',
              style: TextStyle(color: AppColors.panelMuted),
            ),
            items: [
              for (final i in items)
                DropdownMenuItem(
                  value: i.id,
                  child: Text(
                    '${i.name} (${_fmt(i.quantityOnHand)} ${i.unit})',
                    style: const TextStyle(color: AppColors.white),
                  ),
                ),
            ],
            onChanged: (v) => setState(() => _itemId = v),
          ),
          const SizedBox(height: 16),
          Text(
            qtyLabel,
            style: const TextStyle(color: AppColors.panelMuted, fontSize: 12),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _qtyCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: const TextStyle(
              color: AppColors.white,
              fontSize: 28,
              fontWeight: FontWeight.w700,
            ),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
            ],
            decoration: _dec(hint: '0'),
          ),
          const SizedBox(height: 16),
          const Text(
            'Motivo',
            style: TextStyle(color: AppColors.panelMuted, fontSize: 12),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final r in reasons)
                ChoiceChip(
                  label: Text(r),
                  selected: _reason == r,
                  onSelected: (_) => setState(() => _reason = r),
                  selectedColor: AppColors.brandPrimary,
                  labelStyle: TextStyle(
                    color: _reason == r
                        ? AppColors.white
                        : AppColors.panelMuted,
                  ),
                  backgroundColor: AppColors.panelChip,
                ),
            ],
          ),
          const SizedBox(height: 16),
          const Text(
            'Nota (opcional)',
            style: TextStyle(color: AppColors.panelMuted, fontSize: 12),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _noteCtrl,
            style: const TextStyle(color: AppColors.white),
            maxLines: 2,
            decoration: _dec(hint: 'Detalle breve'),
          ),
          const SizedBox(height: 28),
          FilledButton(
            onPressed: _busy ? null : _save,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.brandPrimary,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            child: Text(_busy ? 'Guardando…' : 'Guardar'),
          ),
        ],
      ),
    );
  }

  InputDecoration _dec({String? hint}) => InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(color: AppColors.panelMuted),
    filled: true,
    fillColor: AppColors.panelCard,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide.none,
    ),
  );

  String _fmt(double n) =>
      n == n.roundToDouble() ? n.toInt().toString() : n.toStringAsFixed(2);
}
