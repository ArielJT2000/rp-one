import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../core/input/cai_invoice_formatter.dart';
import '../../../../core/services/audit_log_service.dart';
import '../../../../core/widgets/panel_nav.dart';
import '../../../authentication/presentation/providers/auth_providers.dart';
import '../../../receipts/domain/expense_area.dart';
import '../../../receipts/domain/receipt_category.dart';
import '../../../receipts/domain/receipt_voucher.dart';
import '../../../receipts/presentation/providers/receipts_provider.dart';
import '../panel_background.dart';

/// Editar o anular un gasto dentro de la ventana de 30 días.
class EditExpensePage extends ConsumerStatefulWidget {
  const EditExpensePage({super.key, required this.receiptId});

  final String receiptId;

  @override
  ConsumerState<EditExpensePage> createState() => _EditExpensePageState();
}

class _EditExpensePageState extends ConsumerState<EditExpensePage> {
  final _supplierCtrl = TextEditingController();
  final _productCtrl = TextEditingController();
  final _invoiceCtrl = TextEditingController();
  final _exemptCtrl = TextEditingController();
  final _taxed15Ctrl = TextEditingController();
  final _taxed18Ctrl = TextEditingController();
  final _discountCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  final _picker = ImagePicker();

  DateTime _invoiceDate = DateTime.now();
  ExpenseArea _area = ExpenseArea.produccion;
  ReceiptCategory _category = ReceiptCategory.combustible;
  PaymentMethod _payment = PaymentMethod.efectivo;
  DateTime? _dueDate;
  String? _pickedLabel;
  Uint8List? _pickedBytes;
  bool _pickedIsPdf = false;
  bool _saving = false;
  bool _hydrated = false;

  @override
  void dispose() {
    _supplierCtrl.dispose();
    _productCtrl.dispose();
    _invoiceCtrl.dispose();
    _exemptCtrl.dispose();
    _taxed15Ctrl.dispose();
    _taxed18Ctrl.dispose();
    _discountCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  void _hydrate(ReceiptVoucher e) {
    if (_hydrated) return;
    _hydrated = true;
    _supplierCtrl.text = e.supplierName;
    _productCtrl.text = e.product;
    _invoiceCtrl.text = e.invoiceNumber;
    _exemptCtrl.text = _centsToText(e.exemptCents);
    _taxed15Ctrl.text = _centsToText(e.taxed15Cents);
    _taxed18Ctrl.text = _centsToText(e.taxed18Cents);
    _discountCtrl.text = _centsToText(e.discountCents);
    _notesCtrl.text = e.notes ?? '';
    _invoiceDate = e.invoiceDate;
    _area = e.area;
    _category = e.category;
    _payment = e.paymentMethod;
    _dueDate = e.dueDate;
    _pickedLabel = e.attachmentLabel;
    _pickedBytes = e.attachmentBytes;
    _pickedIsPdf = e.isPdf;
  }

  String _centsToText(int cents) {
    if (cents == 0) return '';
    return (cents / 100).toStringAsFixed(2);
  }

  int _parseCents(String raw) {
    final cleaned = raw.trim().replaceAll(',', '').replaceAll('L', '').trim();
    if (cleaned.isEmpty) return 0;
    final v = double.tryParse(cleaned);
    if (v == null) return 0;
    return (v * 100).round();
  }

  int get _exempt => _parseCents(_exemptCtrl.text);
  int get _t15 => _parseCents(_taxed15Ctrl.text);
  int get _t18 => _parseCents(_taxed18Ctrl.text);
  int get _disc => _parseCents(_discountCtrl.text);
  int get _total => ReceiptVoucher.computeTotalCents(
        exemptCents: _exempt,
        taxed15Cents: _t15,
        taxed18Cents: _t18,
        discountCents: _disc,
      );

  Future<void> _pickPhoto(ImageSource source) async {
    try {
      final file = await _picker.pickImage(
        source: source,
        imageQuality: 72,
        maxWidth: 1280,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      setState(() {
        _pickedLabel = file.name;
        _pickedBytes = bytes;
        _pickedIsPdf = false;
      });
    } catch (e) {
      _toast('No se pudo abrir cámara/galería: $e');
    }
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _invoiceDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 1)),
      builder: (context, child) => Theme(
        data: ThemeData.dark().copyWith(
          colorScheme: const ColorScheme.dark(
            primary: AppColors.brandPrimary,
            surface: AppColors.panelCard,
          ),
        ),
        child: child!,
      ),
    );
    if (picked != null) setState(() => _invoiceDate = picked);
  }

  Future<void> _save(ReceiptVoucher original) async {
    if (_saving) return;
    final user = ref.read(currentUserProvider);
    if (user == null ||
        !canEditFinanceRecord(
          user: user,
          createdByUid: original.createdByUid,
          createdAt: original.createdAt,
          isVoided: original.isVoided,
        )) {
      _toast('No puedes editar este registro.');
      return;
    }
    if (_exempt + _t15 + _t18 <= 0) {
      _toast('Ingresa al menos un monto.');
      return;
    }
    if (_pickedLabel == null || _pickedLabel!.isEmpty) {
      _toast('La foto de la factura es necesaria.');
      return;
    }

    setState(() => _saving = true);
    try {
      final payable = _payment.countsAsPayable;
      final notesRaw = _notesCtrl.text.trim();
      final updated = original.copyWith(
        supplierName: _supplierCtrl.text.trim(),
        product: _productCtrl.text.trim(),
        invoiceNumber: _invoiceCtrl.text.trim(),
        invoiceDate: _invoiceDate,
        area: _area,
        category: _category,
        paymentMethod: _payment,
        exemptCents: _exempt,
        taxed15Cents: _t15,
        taxed18Cents: _t18,
        discountCents: _disc,
        totalCents: _total,
        isPayable: payable,
        dueDate: payable ? _dueDate : null,
        clearDueDate: !payable,
        notes: notesRaw.isEmpty ? original.notes : notesRaw,
        attachmentLabel: _pickedLabel!,
        attachmentBytes: _pickedBytes ?? original.attachmentBytes,
        isPdf: _pickedIsPdf,
        lines: _productCtrl.text.trim().isEmpty
            ? const []
            : [ReceiptLineItem(description: _productCtrl.text.trim())],
      );
      final receipts = ref.read(receiptsProvider.notifier);
      final syncService = ref.read(receiptSyncServiceProvider);
      receipts.update(updated);

      try {
        final sync = await syncService.syncToGoogleSheets(
          voucher: updated,
          companyId: user.companyId,
        );
        if (sync.attachmentUrl != null) {
          final cur = receipts.byId(updated.id);
          if (cur != null) {
            receipts.update(cur.copyWith(attachmentUrl: sync.attachmentUrl));
          }
        }
        if (!mounted) return;
        if (sync.syncedToSheets) {
          _toast('Cambios guardados · Sheets actualizado');
        } else {
          _toast('Guardado local. Sheets: ${sync.message}');
        }
      } catch (e) {
        debugPrint('edit expense sync: $e');
        if (mounted) _toast('Guardado local. Sheets falló: $e');
      }

      if (!mounted) return;
      context.pop();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _void(ReceiptVoucher original) async {
    final user = ref.read(currentUserProvider);
    if (user == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.panelCard,
        title: const Text(
          'Anular gasto',
          style: TextStyle(color: AppColors.white),
        ),
        content: const Text(
          'El registro dejará de sumar en los totales. No se borra del historial.',
          style: TextStyle(color: AppColors.panelMuted),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.expense),
            child: const Text('Anular'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    final syncService = ref.read(receiptSyncServiceProvider);
    final voided = ref.read(receiptsProvider.notifier).voidExpense(
          receiptId: original.id,
          voidedByUid: user.uid,
          voidReason: 'Corrección desde Modificar datos',
        );
    if (voided == null) {
      _toast('No se pudo anular.');
      return;
    }
    try {
      await syncService.syncToGoogleSheets(
        voucher: voided.copyWith(
          notes: 'ANULADO · ${voided.voidReason ?? ''}',
          totalCents: 0,
          exemptCents: 0,
          taxed15Cents: 0,
          taxed18Cents: 0,
          discountCents: 0,
        ),
        companyId: user.companyId,
      );
    } catch (e) {
      debugPrint('void expense sync: $e');
    }
    // ignore: discarded_futures
    AuditLogService().log(
      companyId: user.companyId,
      action: 'void_expense',
      entityType: 'expense',
      entityId: voided.id,
      detail: voided.voidReason ?? '',
    );
    if (!mounted) return;
    _toast('Gasto anulado.');
    context.pop();
  }

  void _toast(String m) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  @override
  Widget build(BuildContext context) {
    ReceiptVoucher? expense;
    for (final e in ref.watch(receiptsProvider)) {
      if (e.id == widget.receiptId) expense = e;
    }

    if (expense == null || expense.isVoided) {
      return DecoratedBox(
        decoration: PanelBackground.decoration,
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: SafeArea(
            child: Column(
              children: [
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: Row(
                    children: [
                      PanelBackButton(),
                      Text(
                        'Gasto',
                        style: TextStyle(
                          color: AppColors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Center(
                    child: Text(
                      expense?.isVoided == true
                          ? 'Este gasto ya fue anulado.'
                          : 'Registro no encontrado.',
                      style: const TextStyle(color: AppColors.panelMuted),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    _hydrate(expense);
    final user = ref.watch(currentUserProvider);
    final canEdit = user != null &&
        canEditFinanceRecord(
          user: user,
          createdByUid: expense.createdByUid,
          createdAt: expense.createdAt,
          isVoided: expense.isVoided,
        );
    final totalLabel = NumberFormat.currency(symbol: 'L ', decimalDigits: 2)
        .format(_total / 100);
    final dateLabel = DateFormat('dd/MM/yyyy').format(_invoiceDate);

    return DecoratedBox(
      decoration: PanelBackground.decoration,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            children: [
              const Row(
                children: [
                  PanelBackButton(),
                  Expanded(
                    child: Text(
                      'Editar gasto',
                      style: TextStyle(
                        color: AppColors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _field(_supplierCtrl, 'Proveedor'),
              const SizedBox(height: 12),
              _field(_productCtrl, 'Producto'),
              const SizedBox(height: 12),
              Material(
                color: AppColors.panelCard,
                borderRadius: BorderRadius.circular(14),
                child: ListTile(
                  title: Text(
                    'Fecha: $dateLabel',
                    style: const TextStyle(color: AppColors.white),
                  ),
                  trailing: const Icon(
                    Icons.calendar_today_outlined,
                    color: AppColors.panelMuted,
                  ),
                  onTap: canEdit ? _pickDate : null,
                ),
              ),
              const SizedBox(height: 12),
              _field(
                _invoiceCtrl,
                'Número de factura',
                formatters: [CaiInvoiceNumberFormatter()],
                keyboard: TextInputType.number,
              ),
              const SizedBox(height: 16),
              const Text(
                'Montos',
                style: TextStyle(
                  color: AppColors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 17,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(child: _money(_taxed15Ctrl, 'Gravado 15%')),
                  const SizedBox(width: 10),
                  Expanded(child: _money(_taxed18Ctrl, 'Gravado 18%')),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(child: _money(_exemptCtrl, 'Exento')),
                  const SizedBox(width: 10),
                  Expanded(child: _money(_discountCtrl, 'Descuento')),
                ],
              ),
              const SizedBox(height: 12),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColors.panelCard,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      const Text(
                        'TOTAL',
                        style: TextStyle(color: AppColors.panelMuted),
                      ),
                      const Spacer(),
                      Text(
                        totalLabel,
                        style: const TextStyle(
                          color: AppColors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 18,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Factura / comprobante',
                style: TextStyle(
                  color: AppColors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed:
                          canEdit ? () => _pickPhoto(ImageSource.camera) : null,
                      icon: const Icon(Icons.photo_camera_outlined),
                      label: const Text('Cámara'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: canEdit
                          ? () => _pickPhoto(ImageSource.gallery)
                          : null,
                      icon: const Icon(Icons.photo_library_outlined),
                      label: const Text('Galería'),
                    ),
                  ),
                ],
              ),
              if (_pickedLabel != null) ...[
                const SizedBox(height: 8),
                Text(
                  _pickedLabel!,
                  style: const TextStyle(color: AppColors.panelMuted),
                ),
              ],
              const SizedBox(height: 12),
              _field(_notesCtrl, 'Notas', maxLines: 2),
              const SizedBox(height: 24),
              FilledButton(
                onPressed:
                    (!canEdit || _saving) ? null : () => _save(expense!),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.actionBlue,
                  foregroundColor: AppColors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
                child: _saving
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Guardar cambios'),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed:
                    (!canEdit || _saving) ? null : () => _void(expense!),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.expense,
                  side: const BorderSide(color: AppColors.expense),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                child: const Text('Anular registro'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _field(
    TextEditingController c,
    String label, {
    int maxLines = 1,
    List<TextInputFormatter>? formatters,
    TextInputType? keyboard,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: Color(0xFFAEAEB2))),
        const SizedBox(height: 8),
        TextFormField(
          controller: c,
          maxLines: maxLines,
          inputFormatters: formatters,
          keyboardType: keyboard,
          onChanged: (_) => setState(() {}),
          style: const TextStyle(color: AppColors.white),
          decoration: InputDecoration(
            filled: true,
            fillColor: AppColors.panelCard,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide.none,
            ),
          ),
        ),
      ],
    );
  }

  Widget _money(TextEditingController c, String label) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: Color(0xFFAEAEB2))),
        const SizedBox(height: 8),
        TextFormField(
          controller: c,
          onChanged: (_) => setState(() {}),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
          ],
          style: const TextStyle(color: AppColors.white),
          decoration: InputDecoration(
            filled: true,
            fillColor: AppColors.panelCard,
            prefixText: 'L ',
            prefixStyle: const TextStyle(color: AppColors.panelMuted),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide.none,
            ),
          ),
        ),
      ],
    );
  }
}
