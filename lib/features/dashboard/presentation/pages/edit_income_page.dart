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
import '../../../receipts/domain/income_entry.dart';
import '../../../receipts/presentation/providers/receipts_provider.dart';
import '../panel_background.dart';

/// Editar o anular un ingreso dentro de la ventana de 30 días.
class EditIncomePage extends ConsumerStatefulWidget {
  const EditIncomePage({super.key, required this.incomeId});

  final String incomeId;

  @override
  ConsumerState<EditIncomePage> createState() => _EditIncomePageState();
}

class _EditIncomePageState extends ConsumerState<EditIncomePage> {
  final _formKey = GlobalKey<FormState>();
  final _clienteCtrl = TextEditingController();
  final _invoiceCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _exemptCtrl = TextEditingController();
  final _taxed15Ctrl = TextEditingController();
  final _taxed18Ctrl = TextEditingController();
  final _discountCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  final _picker = ImagePicker();

  DateTime _invoiceDate = DateTime.now();
  bool _isPayable = false;
  DateTime? _dueDate;
  String? _pickedLabel;
  Uint8List? _pickedBytes;
  bool _saving = false;
  bool _hydrated = false;

  @override
  void dispose() {
    _clienteCtrl.dispose();
    _invoiceCtrl.dispose();
    _descCtrl.dispose();
    _exemptCtrl.dispose();
    _taxed15Ctrl.dispose();
    _taxed18Ctrl.dispose();
    _discountCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  void _hydrate(IncomeEntry entry) {
    if (_hydrated) return;
    _hydrated = true;
    _clienteCtrl.text = entry.cliente;
    _invoiceCtrl.text = entry.invoiceNumber;
    _descCtrl.text = entry.description;
    _exemptCtrl.text = _centsToText(entry.exemptCents);
    _taxed15Ctrl.text = _centsToText(entry.taxed15Cents);
    _taxed18Ctrl.text = _centsToText(entry.taxed18Cents);
    _discountCtrl.text = _centsToText(entry.discountCents);
    _notesCtrl.text = entry.notes ?? '';
    _invoiceDate = entry.invoiceDate;
    _isPayable = entry.isPendingCollection;
    _dueDate = entry.dueDate;
    _pickedLabel = entry.attachmentLabel;
    _pickedBytes = entry.attachmentBytes;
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
  int get _total => IncomeEntry.computeTotalCents(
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

  Future<void> _save(IncomeEntry original) async {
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
    if (_pickedLabel == null ||
        (_pickedBytes == null || _pickedBytes!.isEmpty) &&
            (original.attachmentUrl == null ||
                original.attachmentUrl!.isEmpty) &&
            original.attachmentBytes == null) {
      _toast('La foto de la factura es necesaria.');
      return;
    }

    setState(() => _saving = true);
    try {
      final notesRaw = _notesCtrl.text.trim();
      final updated = original.copyWith(
        cliente: _clienteCtrl.text.trim(),
        invoiceNumber: _invoiceCtrl.text.trim(),
        invoiceDate: _invoiceDate,
        description: _descCtrl.text.trim(),
        exemptCents: _exempt,
        taxed15Cents: _t15,
        taxed18Cents: _t18,
        discountCents: _disc,
        totalCents: _total,
        isPendingCollection: _isPayable,
        dueDate: _isPayable ? _dueDate : null,
        clearDueDate: !_isPayable,
        notes: notesRaw.isEmpty ? original.notes : notesRaw,
        attachmentLabel: _pickedLabel ?? original.attachmentLabel,
        attachmentBytes: _pickedBytes ?? original.attachmentBytes,
      );
      final incomes = ref.read(incomesProvider.notifier);
      final sync = ref.read(receiptSyncServiceProvider);
      final companyId = user.companyId;
      incomes.update(updated);

      // Esperar Sheets aquí: si hacemos pop antes, el sync usa `ref` ya invalidado.
      String? attachmentUrl = updated.attachmentUrl ?? original.attachmentUrl;
      try {
        if (_pickedBytes != null &&
            _pickedBytes!.isNotEmpty &&
            _pickedLabel != null) {
          final url = await sync.uploadAttachment(
            companyId: companyId,
            receiptId: updated.id,
            fileName: _pickedLabel!,
            bytes: _pickedBytes!,
            isPdf: false,
          );
          if (url != null) {
            attachmentUrl = url;
            final cur = incomes.byId(updated.id);
            if (cur != null) {
              incomes.update(cur.copyWith(attachmentUrl: url));
            }
          }
        }
        final sheet = await sync.syncIncomeToGoogleSheets(
          receiptId: updated.id,
          invoiceDate: updated.invoiceDate,
          businessId: updated.businessId,
          businessName: updated.businessName,
          cliente: updated.cliente,
          numeroFactura: updated.invoiceNumber,
          descripcion: updated.description,
          exemptCents: updated.exemptCents,
          taxed15Cents: updated.taxed15Cents,
          taxed18Cents: updated.taxed18Cents,
          discountCents: updated.discountCents,
          isvCents: updated.isvCents,
          totalCents: updated.totalCents,
          notes: updated.notes,
          attachmentUrl: attachmentUrl,
        );
        if (!mounted) return;
        if (sheet.syncedToSheets) {
          _toast('Cambios guardados · Sheets actualizado');
        } else {
          _toast('Guardado local. Sheets: ${sheet.message}');
        }
      } catch (e) {
        debugPrint('edit income sync: $e');
        if (mounted) _toast('Guardado local. Sheets falló: $e');
      }

      if (!mounted) return;
      context.pop();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _void(IncomeEntry original) async {
    final user = ref.read(currentUserProvider);
    if (user == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.panelCard,
        title: const Text(
          'Anular ingreso',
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

    final sync = ref.read(receiptSyncServiceProvider);
    final voided = ref.read(incomesProvider.notifier).voidIncome(
          incomeId: original.id,
          voidedByUid: user.uid,
          voidReason: 'Corrección desde Modificar datos',
        );
    if (voided == null) {
      _toast('No se pudo anular.');
      return;
    }
    try {
      await sync.syncIncomeToGoogleSheets(
        receiptId: voided.id,
        invoiceDate: voided.invoiceDate,
        businessId: voided.businessId,
        businessName: voided.businessName,
        cliente: voided.cliente,
        numeroFactura: voided.invoiceNumber,
        descripcion: voided.description,
        exemptCents: 0,
        taxed15Cents: 0,
        taxed18Cents: 0,
        discountCents: 0,
        isvCents: 0,
        totalCents: 0,
        notes: 'ANULADO · ${voided.voidReason ?? ''}',
        attachmentUrl: voided.attachmentUrl,
        voided: true,
      );
    } catch (e) {
      debugPrint('void income sync: $e');
    }
    // ignore: discarded_futures
    AuditLogService().log(
      companyId: user.companyId,
      action: 'void_income',
      entityType: 'income',
      entityId: voided.id,
      detail: voided.voidReason ?? '',
    );
    if (!mounted) return;
    _toast('Ingreso anulado.');
    context.pop();
  }

  void _toast(String m) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  @override
  Widget build(BuildContext context) {
    final found = ref.watch(incomesProvider);
    IncomeEntry? income;
    for (final i in found) {
      if (i.id == widget.incomeId) income = i;
    }

    if (income == null) {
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
                        'Ingreso',
                        style: TextStyle(
                          color: AppColors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                const Expanded(
                  child: Center(
                    child: Text(
                      'Registro no encontrado.',
                      style: TextStyle(color: AppColors.panelMuted),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (income.isVoided) {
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
                        'Ingreso anulado',
                        style: TextStyle(
                          color: AppColors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                const Expanded(
                  child: Center(
                    child: Text(
                      'Este ingreso ya fue anulado.',
                      style: TextStyle(color: AppColors.panelMuted),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    _hydrate(income);
    final user = ref.watch(currentUserProvider);
    final canEdit = user != null &&
        canEditFinanceRecord(
          user: user,
          createdByUid: income.createdByUid,
          createdAt: income.createdAt,
          isVoided: income.isVoided,
        );
    final totalLabel = NumberFormat.currency(symbol: 'L ', decimalDigits: 2)
        .format(_total / 100);
    final dateLabel = DateFormat('dd/MM/yyyy').format(_invoiceDate);

    return DecoratedBox(
      decoration: PanelBackground.decoration,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
              children: [
                const Row(
                  children: [
                    PanelBackButton(),
                    Expanded(
                      child: Text(
                        'Editar ingreso',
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
                _field(_clienteCtrl, 'Cliente'),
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
                const SizedBox(height: 12),
                _field(_descCtrl, 'Descripción', maxLines: 2),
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
                    Expanded(
                      child: _money(_taxed15Ctrl, 'Gravado 15%'),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _money(_taxed18Ctrl, 'Gravado 18%'),
                    ),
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
                            color: AppColors.income,
                            fontWeight: FontWeight.w700,
                            fontSize: 18,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Material(
                  color: AppColors.panelCard,
                  borderRadius: BorderRadius.circular(14),
                  child: SwitchListTile(
                    value: _isPayable,
                    onChanged: canEdit
                        ? (v) => setState(() {
                              _isPayable = v;
                              if (!v) _dueDate = null;
                            })
                        : null,
                    title: const Text(
                      'Cobro pendiente',
                      style: TextStyle(color: AppColors.white),
                    ),
                    activeThumbColor: AppColors.white,
                    activeTrackColor: AppColors.pending,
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
                  onPressed: (!canEdit || _saving) ? null : () => _save(income!),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF1F8A4C),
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
                  onPressed: (!canEdit || _saving) ? null : () => _void(income!),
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
