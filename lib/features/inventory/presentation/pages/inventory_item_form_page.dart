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

class InventoryItemFormPage extends ConsumerStatefulWidget {
  const InventoryItemFormPage({this.existing, super.key});

  final InventoryItem? existing;

  @override
  ConsumerState<InventoryItemFormPage> createState() =>
      _InventoryItemFormPageState();
}

class _InventoryItemFormPageState extends ConsumerState<InventoryItemFormPage> {
  late final TextEditingController _name;
  late final TextEditingController _unit;
  late final TextEditingController _qty;
  late final TextEditingController _reorder;
  late final TextEditingController _category;
  var _busy = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _name = TextEditingController(text: e?.name ?? '');
    _unit = TextEditingController(text: e?.unit ?? 'und');
    _qty = TextEditingController(
      text: e == null ? '0' : _fmt(e.quantityOnHand),
    );
    _reorder = TextEditingController(
      text: e == null ? '0' : _fmt(e.reorderLevel),
    );
    _category = TextEditingController(text: e?.category ?? '');
  }

  @override
  void dispose() {
    _name.dispose();
    _unit.dispose();
    _qty.dispose();
    _reorder.dispose();
    _category.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final user = ref.read(currentUserProvider);
    if (!(user?.can(AppPermission.manageInventory) ?? false)) {
      _toast('Sin permiso.');
      return;
    }
    final name = _name.text.trim();
    if (name.isEmpty) {
      _toast('El nombre es obligatorio.');
      return;
    }
    final unit = _unit.text.trim().isEmpty ? 'und' : _unit.text.trim();
    final qty = double.tryParse(_qty.text.replaceAll(',', '.')) ?? 0;
    final reorder = double.tryParse(_reorder.text.replaceAll(',', '.')) ?? 0;

    setState(() => _busy = true);
    try {
      final repo = ref.read(inventoryRepositoryProvider);
      final businessId = ref.read(inventoryBusinessIdProvider);
      final category = _category.text.trim().isEmpty
          ? null
          : _category.text.trim();
      late final InventoryItem synced;
      if (widget.existing == null) {
        synced = await repo.createItem(
          companyId: AppConstants.companyDemoId,
          businessId: businessId,
          name: name,
          unit: unit,
          quantityOnHand: qty < 0 ? 0 : qty,
          reorderLevel: reorder < 0 ? 0 : reorder,
          category: category,
        );
      } else {
        await repo.updateItemMeta(
          companyId: AppConstants.companyDemoId,
          businessId: businessId,
          itemId: widget.existing!.id,
          name: name,
          unit: unit,
          reorderLevel: reorder < 0 ? 0 : reorder,
        );
        synced = widget.existing!.copyWith(
          name: name,
          unit: unit,
          reorderLevel: reorder < 0 ? 0 : reorder,
          category: category,
          updatedAt: DateTime.now(),
        );
      }
      // Sheets en segundo plano: no bloquear el guardado en la app.
      unawaited(
        InventorySyncService().syncItem(businessId: businessId, item: synced),
      );
      if (mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              widget.existing == null
                  ? 'Producto creado. Revisa la pestaña Inventario en el Sheet de ${InventoryBusinessIds.label(businessId)}.'
                  : 'Producto actualizado',
            ),
          ),
        );
      }
    } catch (e) {
      _toast('$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _toast(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  @override
  Widget build(BuildContext context) {
    final editing = widget.existing != null;
    final businessId = ref.watch(inventoryBusinessIdProvider);

    return Scaffold(
      backgroundColor: AppColors.surfaceDark,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text(editing ? 'Editar producto' : 'Nuevo producto'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            InventoryBusinessIds.label(businessId),
            style: const TextStyle(color: AppColors.panelMuted),
          ),
          const SizedBox(height: 16),
          _label('Nombre'),
          TextField(
            controller: _name,
            style: const TextStyle(color: AppColors.white),
            textCapitalization: TextCapitalization.sentences,
            decoration: _dec(hint: 'Ej. Pollo, Maseca, Aguacate'),
          ),
          const SizedBox(height: 14),
          _label('Unidad'),
          TextField(
            controller: _unit,
            style: const TextStyle(color: AppColors.white),
            decoration: _dec(hint: 'und, lb, L, kg…'),
          ),
          if (!editing) ...[
            const SizedBox(height: 14),
            _label('Stock inicial'),
            TextField(
              controller: _qty,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
              ],
              style: const TextStyle(color: AppColors.white),
              decoration: _dec(hint: '0'),
            ),
          ],
          const SizedBox(height: 14),
          _label('Mínimo (alerta)'),
          TextField(
            controller: _reorder,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
            ],
            style: const TextStyle(color: AppColors.white),
            decoration: _dec(hint: '0 = sin alerta'),
          ),
          const SizedBox(height: 14),
          _label('Categoría (opcional)'),
          TextField(
            controller: _category,
            style: const TextStyle(color: AppColors.white),
            decoration: _dec(hint: 'Insumos, Bebidas, Menú…'),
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

  Widget _label(String t) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      t,
      style: const TextStyle(color: AppColors.panelMuted, fontSize: 12),
    ),
  );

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
