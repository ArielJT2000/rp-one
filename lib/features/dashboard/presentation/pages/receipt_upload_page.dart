import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../core/input/cai_invoice_formatter.dart';
import '../../../../core/widgets/panel_nav.dart';
import '../../../authentication/presentation/providers/auth_providers.dart';
import '../../../businesses/domain/entities/business.dart';
import '../../../businesses/presentation/providers/business_providers.dart';
import '../../../receipts/domain/expense_area.dart';
import '../../../receipts/domain/receipt_category.dart';
import '../../../receipts/data/receipt_sync_service.dart';
import '../../../receipts/domain/receipt_voucher.dart';
import '../../../receipts/presentation/providers/receipts_provider.dart';
import '../panel_background.dart';

/// Registro de gasto alineado al Excel «Gastos» + comprobante adjunto.
class ReceiptUploadPage extends ConsumerStatefulWidget {
  const ReceiptUploadPage({super.key});

  @override
  ConsumerState<ReceiptUploadPage> createState() => _ReceiptUploadPageState();
}

class _ReceiptUploadPageState extends ConsumerState<ReceiptUploadPage> {
  final _formKey = GlobalKey<FormState>();
  final _supplierCtrl = TextEditingController();
  final _productCtrl = TextEditingController();
  final _invoiceCtrl = TextEditingController();
  final _exemptCtrl = TextEditingController();
  final _taxed15Ctrl = TextEditingController();
  final _taxed18Ctrl = TextEditingController();
  final _discountCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  String? _businessId;
  String? _pickedLabel;
  Uint8List? _pickedBytes;
  bool _pickedIsPdf = false;
  bool _saving = false;
  ExpenseArea _area = ExpenseArea.produccion;
  ReceiptCategory _category = ReceiptCategory.combustible;
  PaymentMethod _payment = PaymentMethod.efectivo;
  DateTime _invoiceDate = DateTime.now();
  DateTime? _dueDate;
  final _picker = ImagePicker();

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

  int _parseMoneyToCents(String raw) {
    final cleaned = raw.trim().replaceAll(',', '').replaceAll('L', '').trim();
    if (cleaned.isEmpty) return 0;
    final value = double.tryParse(cleaned);
    if (value == null) return 0;
    return (value * 100).round();
  }

  int get _exemptCents => _parseMoneyToCents(_exemptCtrl.text);
  int get _taxed15Cents => _parseMoneyToCents(_taxed15Ctrl.text);
  int get _taxed18Cents => _parseMoneyToCents(_taxed18Ctrl.text);
  int get _discountCents => _parseMoneyToCents(_discountCtrl.text);
  int get _isv15Cents => (_taxed15Cents * 0.15).round();
  int get _isv18Cents => (_taxed18Cents * 0.18).round();
  int get _subtotalCents =>
      _exemptCents + _taxed15Cents + _taxed18Cents - _discountCents;
  int get _liveTotalCents => ReceiptVoucher.computeTotalCents(
        exemptCents: _exemptCents,
        taxed15Cents: _taxed15Cents,
        taxed18Cents: _taxed18Cents,
        discountCents: _discountCents,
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
      final msg = e.toString();
      if (msg.contains('channel-error') || msg.contains('pigeon')) {
        _toast(
          'El plugin de cámara no está enlazado. Detén la app (q) y vuelve '
          'a ejecutar: flutter run',
        );
      } else {
        _toast('No se pudo abrir la cámara/galería: $e');
      }
    }
  }

  void _useDemoPhoto() {
    setState(() {
      _pickedLabel = 'comprobante_demo.jpg';
      _pickedBytes = demoReceiptImageBytes();
      _pickedIsPdf = false;
    });
    _toast('Foto de prueba lista.');
  }

  Future<DateTime?> _pickAnyDate({
    required DateTime initial,
    DateTime? firstDate,
    DateTime? lastDate,
  }) async {
    return showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: firstDate ?? DateTime(2020),
      lastDate: lastDate ?? DateTime.now().add(const Duration(days: 365 * 2)),
      builder: (context, child) {
        return Theme(
          data: ThemeData.dark().copyWith(
            colorScheme: const ColorScheme.dark(
              primary: AppColors.brandPrimary,
              surface: AppColors.panelCard,
            ),
          ),
          child: child!,
        );
      },
    );
  }

  Future<void> _pickDate() async {
    final picked = await _pickAnyDate(
      initial: _invoiceDate,
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (picked != null) setState(() => _invoiceDate = picked);
  }

  Future<void> _pickDueDate() async {
    final initial = _dueDate ??
        _invoiceDate.add(const Duration(days: 15));
    final picked = await _pickAnyDate(
      initial: initial.isBefore(_invoiceDate) ? _invoiceDate : initial,
      firstDate: _invoiceDate,
    );
    if (picked != null) setState(() => _dueDate = picked);
  }

  Future<void> _submit(List<Business> businesses) async {
    if (_saving) return;
    if (!_formKey.currentState!.validate()) return;

    if (_businessId == null) {
      _toast('Selecciona el negocio (Pepsi o Tortillería).');
      return;
    }
    if (_pickedLabel == null ||
        _pickedBytes == null ||
        _pickedBytes!.isEmpty) {
      _toast('Adjunta la foto de la factura.');
      return;
    }

    final exempt = _parseMoneyToCents(_exemptCtrl.text);
    final t15 = _parseMoneyToCents(_taxed15Ctrl.text);
    final t18 = _parseMoneyToCents(_taxed18Ctrl.text);
    final discount = _parseMoneyToCents(_discountCtrl.text);
    if (exempt + t15 + t18 <= 0) {
      _toast('Ingresa al menos un monto (exento o gravado).');
      return;
    }
    if (_payment == PaymentMethod.porPagar && _dueDate == null) {
      _toast('Elige la fecha a pagar del crédito.');
      return;
    }

    final business = businesses.firstWhere((b) => b.id == _businessId);
    final user = ref.read(currentUserProvider);
    final companyId = user?.companyId ?? business.companyId;

    setState(() => _saving = true);
    try {
      final notesRaw = _notesCtrl.text.trim();
      final dueLabel = _dueDate == null
          ? null
          : DateFormat('dd/MM/yyyy').format(_dueDate!);
      final notesParts = [
        if (_payment == PaymentMethod.porPagar) 'Crédito',
        if (dueLabel != null) 'Pagar antes: $dueLabel',
        if (notesRaw.isNotEmpty) notesRaw,
      ];
      final saved = ref.read(receiptsProvider.notifier).create(
            businessId: business.id,
            businessName: business.name,
            supplierName: _supplierCtrl.text.trim(),
            invoiceNumber: _invoiceCtrl.text.trim(),
            invoiceDate: _invoiceDate,
            area: _area,
            category: _category,
            paymentMethod: _payment,
            product: _productCtrl.text.trim(),
            exemptCents: exempt,
            taxed15Cents: t15,
            taxed18Cents: t18,
            discountCents: discount,
            attachmentLabel: _pickedLabel!,
            notes: notesParts.isEmpty ? null : notesParts.join(' · '),
            attachmentBytes: _pickedBytes,
            isPdf: _pickedIsPdf,
            dueDate: _dueDate,
            createdByUid: user?.uid,
            createdByName: user?.displayName ?? user?.email,
          );

      // Capturar dependencias antes del pop (ref no sirve tras desmontar).
      final syncService = ref.read(receiptSyncServiceProvider);
      final receipts = ref.read(receiptsProvider.notifier);
      // ignore: discarded_futures
      () async {
        try {
          final sync = await syncService.syncToGoogleSheets(
            voucher: saved,
            companyId: companyId,
          );
          if (sync.attachmentUrl != null) {
            final current = receipts.byId(saved.id);
            if (current != null) {
              receipts.update(
                current.copyWith(attachmentUrl: sync.attachmentUrl),
              );
            }
          }
        } catch (e) {
          debugPrint('sync expense background: $e');
        }
      }();

      if (!mounted) return;
      await _showResultDialog();
      if (!mounted) return;
      context.go('/dashboard');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _showResultDialog() async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        Future<void>.delayed(const Duration(milliseconds: 850), () {
          if (ctx.mounted) Navigator.of(ctx).pop();
        });
        return AlertDialog(
          backgroundColor: AppColors.panelCard,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          icon: const Icon(
            Icons.check_circle,
            color: AppColors.income,
            size: 48,
          ),
          title: const Text(
            'GUARDADO',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
        );
      },
    );
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final businessesAsync = ref.watch(businessesProvider);
    final selectedScope = ref.watch(businessSelectionProvider);
    // Prefill negocio desde el selector del shell si aún no eligió.
    if (_businessId == null && selectedScope != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _businessId == null) {
          setState(() => _businessId = selectedScope);
        }
      });
    }

    final dateLabel = DateFormat('dd/MM/yyyy').format(_invoiceDate);

    return DecoratedBox(
      decoration: PanelBackground.decoration,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 36),
              children: [
                const Row(
                  children: [
                    PanelBackButton(),
                    Expanded(
                      child: Text(
                        'Registrar gasto',
                        style: TextStyle(
                          color: AppColors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const Text(
                  'La factura va a la pestaña del mes de su fecha '
                  '(ej. factura de septiembre → “Septiembre 2026 gastos”).',
                  style: TextStyle(color: AppColors.panelMuted, fontSize: 15),
                ),
                const SizedBox(height: 12),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppColors.panelCard,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.outlineDark),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.table_chart_outlined,
                          color: AppColors.brandPrimary,
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Destino: ${sheetTabTitleForInvoice(_invoiceDate)}',
                            style: const TextStyle(
                              color: AppColors.white,
                              fontWeight: FontWeight.w600,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                const _SectionTitle('Negocio'),
                const SizedBox(height: 10),
                businessesAsync.when(
                  loading: () => const LinearProgressIndicator(),
                  error: (e, _) => Text('$e'),
                  data: (list) => _BusinessPicker(
                    businesses: list,
                    selectedId: _businessId,
                    onChanged: (id) => setState(() => _businessId = id),
                  ),
                ),
                const SizedBox(height: 22),
                const _SectionTitle('Clasificación'),
                const SizedBox(height: 10),
                _ChipRow<ExpenseArea>(
                  values: ExpenseArea.values,
                  selected: _area,
                  labelOf: (a) => a.labelEs,
                  onSelected: (a) => setState(() => _area = a),
                ),
                const SizedBox(height: 12),
                _ChipRow<ReceiptCategory>(
                  values: ReceiptCategory.values,
                  selected: _category,
                  labelOf: (c) => c.labelEs,
                  onSelected: (c) => setState(() => _category = c),
                ),
                const SizedBox(height: 22),
                const _SectionTitle('Factura'),
                const SizedBox(height: 10),
                _TextBox(
                  controller: _supplierCtrl,
                  label: 'Proveedor',
                  hint: 'Ej. TEXACO, DEMAHSA, TROPIGAS',
                  textCapitalization: TextCapitalization.sentences,
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Requerido' : null,
                ),
                const SizedBox(height: 12),
                _TextBox(
                  controller: _productCtrl,
                  label: 'Producto',
                  hint: 'Ej. 250 lbs maseca, combustible Felipe',
                  textCapitalization: TextCapitalization.sentences,
                ),
                const SizedBox(height: 12),
                _DarkField(
                  label: 'Fecha de factura',
                  child: Material(
                    color: AppColors.panelCard,
                    borderRadius: BorderRadius.circular(14),
                    child: ListTile(
                      title: Text(
                        dateLabel,
                        style: const TextStyle(color: AppColors.white),
                      ),
                      trailing: const Icon(
                        Icons.calendar_today_outlined,
                        color: AppColors.panelMuted,
                      ),
                      onTap: _pickDate,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                _TextBox(
                  controller: _invoiceCtrl,
                  label: 'No. de Factura',
                  hint: '000-001-01-00-213341',
                  keyboardType: TextInputType.number,
                  inputFormatters: [CaiInvoiceNumberFormatter()],
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Requerido' : null,
                ),
                const SizedBox(height: 12),
                const Text(
                  'Forma de pago',
                  style: TextStyle(color: Color(0xFFAEAEB2), fontSize: 14),
                ),
                const SizedBox(height: 8),
                _ChipRow<PaymentMethod>(
                  values: PaymentMethod.values,
                  selected: _payment,
                  labelOf: (p) => p.labelEs,
                  onSelected: (p) => setState(() {
                    _payment = p;
                    if (p != PaymentMethod.porPagar) _dueDate = null;
                  }),
                ),
                if (_payment == PaymentMethod.porPagar) ...[
                  const SizedBox(height: 8),
                  const Text(
                    'Compra a crédito: no suma en Gastos hasta saldarla. '
                    'Aparece en «Crédito».',
                    style: TextStyle(color: AppColors.pending, fontSize: 13),
                  ),
                  const SizedBox(height: 12),
                  _DarkField(
                    label: 'Fecha a pagar',
                    child: Material(
                      color: AppColors.panelCard,
                      borderRadius: BorderRadius.circular(14),
                      child: ListTile(
                        title: Text(
                          _dueDate == null
                              ? 'Elegir fecha de vencimiento'
                              : DateFormat('dd/MM/yyyy').format(_dueDate!),
                          style: TextStyle(
                            color: _dueDate == null
                                ? AppColors.panelMuted
                                : AppColors.white,
                          ),
                        ),
                        trailing: const Icon(
                          Icons.event_available_outlined,
                          color: AppColors.expense,
                        ),
                        onTap: _pickDueDate,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 22),
                const _SectionTitle('Montos', required: true),
                const SizedBox(height: 6),
                const Text(
                  'Llena solo lo que aplique. Subtotal, ISV y total se calculan solos.',
                  style: TextStyle(color: AppColors.panelMuted, fontSize: 13),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _MoneyBox(
                        controller: _taxed15Ctrl,
                        label: 'Monto Gravado 15%',
                        requiredMark: true,
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _MoneyBox(
                        controller: _taxed18Ctrl,
                        label: 'Monto Gravado 18%',
                        requiredMark: true,
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _MoneyBox(
                        controller: _exemptCtrl,
                        label: 'Monto Exento',
                        requiredMark: true,
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _MoneyBox(
                        controller: _discountCtrl,
                        label: 'Descuento',
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _ReadOnlyMoneyBox(
                        label: 'Subtotal',
                        requiredMark: true,
                        cents: _subtotalCents,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _ReadOnlyMoneyBox(
                        label: 'ISV 15%',
                        cents: _isv15Cents,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _ReadOnlyMoneyBox(
                        label: 'ISV 18%',
                        cents: _isv18Cents,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _ReadOnlyMoneyBox(
                        label: 'Total',
                        requiredMark: true,
                        cents: _liveTotalCents,
                        highlight: true,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                const _SectionTitle('Factura / comprobante', required: true),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _AttachButton(
                        icon: Icons.photo_camera_outlined,
                        label: 'Cámara',
                        onTap: () => _pickPhoto(ImageSource.camera),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _AttachButton(
                        icon: Icons.photo_library_outlined,
                        label: 'Galería',
                        onTap: () => _pickPhoto(ImageSource.gallery),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: _useDemoPhoto,
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.actionBlue,
                  ),
                  child: const Text('Usar foto de prueba'),
                ),
                if (_pickedLabel != null) ...[
                  const SizedBox(height: 8),
                  _FileChip(
                    label: _pickedLabel!,
                    bytes: _pickedBytes,
                    isPdf: _pickedIsPdf,
                    onClear: () => setState(() {
                      _pickedLabel = null;
                      _pickedBytes = null;
                      _pickedIsPdf = false;
                    }),
                  ),
                ] else ...[
                  const SizedBox(height: 8),
                  const Text(
                    'Debes adjuntar la foto de la factura para guardar.',
                    style: TextStyle(color: AppColors.panelMuted, fontSize: 13),
                  ),
                ],
                const SizedBox(height: 12),
                _TextBox(
                  controller: _notesCtrl,
                  label: 'Notas (opcional)',
                  hint: 'Detalle extra',
                  maxLines: 2,
                  textCapitalization: TextCapitalization.sentences,
                ),
                const SizedBox(height: 28),
                FilledButton(
                  onPressed: _saving
                      ? null
                      : businessesAsync.maybeWhen(
                          data: (businesses) => () => _submit(businesses),
                          orElse: () => null,
                        ),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.actionBlue,
                    foregroundColor: AppColors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  child: _saving
                      ? const SizedBox(
                          height: 22,
                          width: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Guardar'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text, {this.required = false});
  final String text;
  final bool required;

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        style: const TextStyle(
          color: AppColors.white,
          fontSize: 17,
          fontWeight: FontWeight.w700,
        ),
        children: [
          TextSpan(text: text),
          if (required)
            const TextSpan(
              text: ' *',
              style: TextStyle(color: AppColors.expense),
            ),
        ],
      ),
    );
  }
}

class _DarkField extends StatelessWidget {
  const _DarkField({
    required this.label,
    required this.child,
    this.requiredMark = false,
  });
  final String label;
  final Widget child;
  final bool requiredMark;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(
          TextSpan(
            style: const TextStyle(color: Color(0xFFAEAEB2), fontSize: 14),
            children: [
              TextSpan(text: label),
              if (requiredMark)
                const TextSpan(
                  text: ' *',
                  style: TextStyle(color: AppColors.expense),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        child,
      ],
    );
  }
}

class _TextBox extends StatelessWidget {
  const _TextBox({
    required this.controller,
    required this.label,
    this.hint,
    this.validator,
    this.maxLines = 1,
    this.keyboardType,
    this.inputFormatters,
    this.textCapitalization = TextCapitalization.none,
  });

  final TextEditingController controller;
  final String label;
  final String? hint;
  final String? Function(String?)? validator;
  final int maxLines;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final TextCapitalization textCapitalization;

  @override
  Widget build(BuildContext context) {
    return _DarkField(
      label: label,
      child: TextFormField(
        controller: controller,
        validator: validator,
        maxLines: maxLines,
        keyboardType: keyboardType,
        inputFormatters: inputFormatters,
        textCapitalization: textCapitalization,
        style: const TextStyle(color: AppColors.white),
        decoration: InputDecoration(
          filled: true,
          fillColor: AppColors.panelCard,
          hintText: hint,
          hintStyle: const TextStyle(color: Color(0xFF636366)),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none,
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 14,
          ),
        ),
      ),
    );
  }
}

class _MoneyBox extends StatelessWidget {
  const _MoneyBox({
    required this.controller,
    required this.label,
    this.onChanged,
    this.requiredMark = false,
  });

  final TextEditingController controller;
  final String label;
  final ValueChanged<String>? onChanged;
  final bool requiredMark;

  @override
  Widget build(BuildContext context) {
    return _DarkField(
      label: label,
      requiredMark: requiredMark,
      child: TextFormField(
        controller: controller,
        onChanged: onChanged,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
        ],
        style: const TextStyle(color: AppColors.white),
        decoration: InputDecoration(
          filled: true,
          fillColor: AppColors.panelCard,
          hintText: '0.00',
          hintStyle: const TextStyle(color: Color(0xFF636366)),
          prefixText: 'L ',
          prefixStyle: const TextStyle(color: AppColors.panelMuted),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none,
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 14,
          ),
        ),
      ),
    );
  }
}

class _ReadOnlyMoneyBox extends StatelessWidget {
  const _ReadOnlyMoneyBox({
    required this.label,
    required this.cents,
    this.requiredMark = false,
    this.highlight = false,
  });

  final String label;
  final int cents;
  final bool requiredMark;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final value = NumberFormat.currency(symbol: 'L ', decimalDigits: 2)
        .format(cents / 100);
    return _DarkField(
      label: label,
      requiredMark: requiredMark,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.panelCard.withValues(alpha: 0.65),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.outlineDark),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                color: AppColors.white,
                fontWeight: FontWeight.w700,
                fontSize: highlight ? 16 : 15,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ChipRow<T> extends StatelessWidget {
  const _ChipRow({
    required this.values,
    required this.selected,
    required this.labelOf,
    required this.onSelected,
  });

  final List<T> values;
  final T selected;
  final String Function(T) labelOf;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final value in values)
          ChoiceChip(
            label: Text(labelOf(value)),
            selected: value == selected,
            onSelected: (_) => onSelected(value),
            selectedColor: AppColors.panelChip,
            backgroundColor: AppColors.panelCard,
            labelStyle: TextStyle(
              color: value == selected ? AppColors.white : AppColors.panelMuted,
              fontWeight: FontWeight.w600,
              fontSize: 13,
            ),
            side: BorderSide.none,
          ),
      ],
    );
  }
}

class _BusinessPicker extends StatelessWidget {
  const _BusinessPicker({
    required this.businesses,
    required this.selectedId,
    required this.onChanged,
  });

  final List<Business> businesses;
  final String? selectedId;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final business in businesses) ...[
          Expanded(
            child: Material(
              color: selectedId == business.id
                  ? AppColors.panelChip
                  : AppColors.panelCard,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                onTap: () => onChanged(business.id),
                borderRadius: BorderRadius.circular(14),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Column(
                    children: [
                      Icon(
                        business.id.contains('tortill')
                            ? Icons.bakery_dining
                            : Icons.local_drink_outlined,
                        color: selectedId == business.id
                            ? AppColors.white
                            : AppColors.panelMuted,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        business.name,
                        style: TextStyle(
                          color: selectedId == business.id
                              ? AppColors.white
                              : AppColors.panelMuted,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (business != businesses.last) const SizedBox(width: 10),
        ],
      ],
    );
  }
}

class _AttachButton extends StatelessWidget {
  const _AttachButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.actionBlue.withValues(alpha: 0.22),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 22),
          child: Column(
            children: [
              Icon(icon, color: AppColors.actionBlue, size: 28),
              const SizedBox(height: 8),
              Text(
                label,
                style: const TextStyle(
                  color: AppColors.actionBlue,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FileChip extends StatelessWidget {
  const _FileChip({
    required this.label,
    required this.onClear,
    this.bytes,
    this.isPdf = false,
  });

  final String label;
  final Uint8List? bytes;
  final bool isPdf;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final hasImage = !isPdf && bytes != null && bytes!.isNotEmpty;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.panelCard,
        borderRadius: BorderRadius.circular(14),
      ),
      child: ListTile(
        leading: hasImage
            ? ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.memory(
                  bytes!,
                  width: 44,
                  height: 44,
                  fit: BoxFit.cover,
                ),
              )
            : Icon(
                isPdf ? Icons.picture_as_pdf : Icons.image_outlined,
                color: AppColors.white,
              ),
        title: Text(label, style: const TextStyle(color: AppColors.white)),
        trailing: IconButton(
          onPressed: onClear,
          icon: const Icon(Icons.close, color: AppColors.panelMuted),
        ),
      ),
    );
  }
}
