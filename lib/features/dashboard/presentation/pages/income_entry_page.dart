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
import '../../../receipts/data/receipt_sync_service.dart';
import '../../../receipts/domain/income_entry.dart';
import '../../../receipts/presentation/providers/receipts_provider.dart';
import '../../../users/domain/entities/app_role.dart';
import '../panel_background.dart';

/// Registro de ingreso → pestaña "Mes Año ventas" (tabla verde).
class IncomeEntryPage extends ConsumerStatefulWidget {
  const IncomeEntryPage({super.key});

  @override
  ConsumerState<IncomeEntryPage> createState() => _IncomeEntryPageState();
}

class _IncomeEntryPageState extends ConsumerState<IncomeEntryPage> {
  final _formKey = GlobalKey<FormState>();
  final _clienteCtrl = TextEditingController();
  final _invoiceCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _exemptCtrl = TextEditingController();
  final _taxed15Ctrl = TextEditingController();
  final _taxed18Ctrl = TextEditingController();
  final _discountCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  String? _businessId;
  DateTime _invoiceDate = DateTime.now();
  DateTime? _dueDate;
  bool _saving = false;
  bool _isPayable = false;
  String? _pickedLabel;
  Uint8List? _pickedBytes;
  final _picker = ImagePicker();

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

  int _parseCents(String raw) {
    final cleaned = raw.trim().replaceAll(',', '').replaceAll('L', '').trim();
    if (cleaned.isEmpty) return 0;
    final v = double.tryParse(cleaned);
    if (v == null) return 0;
    return (v * 100).round();
  }

  int get _exemptCents => _parseCents(_exemptCtrl.text);
  int get _taxed15Cents => _parseCents(_taxed15Ctrl.text);
  int get _taxed18Cents => _parseCents(_taxed18Ctrl.text);
  int get _discountCents => _parseCents(_discountCtrl.text);

  int get _isv15Cents => (_taxed15Cents * 0.15).round();
  int get _isv18Cents => (_taxed18Cents * 0.18).round();
  int get _subtotalCents =>
      _exemptCents + _taxed15Cents + _taxed18Cents - _discountCents;
  int get _liveTotal => IncomeEntry.computeTotalCents(
    exemptCents: _exemptCents,
    taxed15Cents: _taxed15Cents,
    taxed18Cents: _taxed18Cents,
    discountCents: _discountCents,
  );

  Future<DateTime?> _pickAnyDate({
    required DateTime initial,
    DateTime? firstDate,
    DateTime? lastDate,
  }) {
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
    final initial = _dueDate ?? _invoiceDate.add(const Duration(days: 15));
    final picked = await _pickAnyDate(
      initial: initial.isBefore(_invoiceDate) ? _invoiceDate : initial,
      firstDate: _invoiceDate,
    );
    if (picked != null) setState(() => _dueDate = picked);
  }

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
      _pickedLabel = 'factura_demo.jpg';
      _pickedBytes = demoReceiptImageBytes();
    });
    _toast('Foto de prueba lista.');
  }

  Future<void> _submit(List<Business> businesses) async {
    if (_saving) return;
    if (!_formKey.currentState!.validate()) return;
    if (_businessId == null) {
      _toast('Selecciona el negocio.');
      return;
    }
    if (_pickedLabel == null || _pickedBytes == null || _pickedBytes!.isEmpty) {
      _toast('Adjunta la foto de la factura.');
      return;
    }
    final exempt = _exemptCents;
    final taxed15 = _taxed15Cents;
    final taxed18 = _taxed18Cents;
    final discount = _discountCents;
    if (exempt + taxed15 + taxed18 <= 0) {
      _toast('Ingresa al menos un monto (exento o gravado).');
      return;
    }
    if (_isPayable && _dueDate == null) {
      _toast('Elige la fecha a cobrar del pendiente.');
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
      final notes = [
        if (_isPayable) 'Cobro pendiente',
        if (dueLabel != null) 'Cobrar antes: $dueLabel',
        if (notesRaw.isNotEmpty) notesRaw,
      ].join(' · ');

      final cliente = _clienteCtrl.text.trim();
      final numeroFactura = _invoiceCtrl.text.trim();
      final descripcion = _descCtrl.text.trim();
      final invoiceDate = _invoiceDate;
      final entryNotes = notes.isEmpty ? null : notes;
      final attachmentLabel = _pickedLabel!;
      final attachmentBytes = _pickedBytes!;
      final isv = _isv15Cents + _isv18Cents;

      final entry = ref
          .read(incomesProvider.notifier)
          .add(
            businessId: business.id,
            businessName: business.name,
            cliente: cliente,
            invoiceNumber: numeroFactura,
            invoiceDate: invoiceDate,
            description: descripcion,
            exemptCents: exempt,
            taxed15Cents: taxed15,
            taxed18Cents: taxed18,
            discountCents: discount,
            isPendingCollection: _isPayable,
            notes: entryNotes,
            dueDate: _dueDate,
            attachmentLabel: attachmentLabel,
            attachmentBytes: attachmentBytes,
            createdByUid: user?.uid,
            createdByName: user?.displayName ?? user?.email,
          );

      // Capturar dependencias antes del pop (ref no sirve tras desmontar).
      final sync = ref.read(receiptSyncServiceProvider);
      final incomes = ref.read(incomesProvider.notifier);
      // ignore: discarded_futures
      () async {
        try {
          String? url;
          url = await sync.uploadAttachment(
            companyId: companyId,
            receiptId: entry.id,
            fileName: attachmentLabel,
            bytes: attachmentBytes,
            isPdf: false,
          );
          if (url != null) {
            final current = incomes.byId(entry.id);
            if (current != null) {
              incomes.update(current.copyWith(attachmentUrl: url));
            }
          }
          await sync.syncIncomeToGoogleSheets(
            receiptId: entry.id,
            invoiceDate: invoiceDate,
            businessId: business.id,
            businessName: business.name,
            cliente: cliente,
            numeroFactura: numeroFactura,
            descripcion: descripcion,
            exemptCents: exempt,
            taxed15Cents: taxed15,
            taxed18Cents: taxed18,
            discountCents: discount,
            isvCents: isv,
            totalCents: entry.totalCents,
            notes: entryNotes,
            attachmentUrl: url,
          );
        } catch (e) {
          debugPrint('sync income background: $e');
        }
      }();

      if (!mounted) return;
      await _showResult();
      if (!mounted) return;
      context.go('/dashboard');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _showResult() async {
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

  void _toast(String m) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  @override
  Widget build(BuildContext context) {
    final businessesAsync = ref.watch(businessesProvider);
    final selectedScope = ref.watch(businessSelectionProvider);
    final canIncome =
        ref.watch(currentUserProvider)?.can(AppPermission.createIncome) ??
        false;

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
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
              children: [
                const Row(
                  children: [
                    PanelBackButton(),
                    Expanded(
                      child: Text(
                        'Nuevo registro de ingreso',
                        style: TextStyle(
                          color: AppColors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  'En Google Sheets abre el archivo del negocio (Pepsi, '
                  'Tortillería o Sigua) y la pestaña del mes — no una '
                  'pestaña con el nombre del negocio.',
                  style: TextStyle(color: AppColors.panelMuted, fontSize: 15),
                ),
                const SizedBox(height: 12),
                _DestinoBanner(
                  label: sheetTabTitleForInvoice(_invoiceDate, kind: 'ventas'),
                ),
                if (!canIncome) ...[
                  const SizedBox(height: 16),
                  const Text(
                    'Tu rol no puede registrar ingresos.',
                    style: TextStyle(color: AppColors.expense),
                  ),
                ],
                const SizedBox(height: 20),
                const _Label('Negocio'),
                const SizedBox(height: 8),
                businessesAsync.when(
                  loading: () => const LinearProgressIndicator(),
                  error: (e, _) => Text('$e'),
                  data: (list) => _BizPicker(
                    businesses: list,
                    selectedId: _businessId,
                    onChanged: (id) => setState(() => _businessId = id),
                  ),
                ),
                const SizedBox(height: 16),
                _Input(
                  controller: _clienteCtrl,
                  label: 'Cliente',
                  hint: 'Ej. Inversiones JRYR, Prodal',
                  textCapitalization: TextCapitalization.sentences,
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Requerido' : null,
                ),
                const SizedBox(height: 12),
                _Label('Fecha factura'),
                const SizedBox(height: 8),
                Material(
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
                const SizedBox(height: 12),
                _Input(
                  controller: _invoiceCtrl,
                  label: 'Número de factura',
                  hint: '000-001-01-00-213341',
                  keyboardType: TextInputType.number,
                  inputFormatters: [CaiInvoiceNumberFormatter()],
                ),
                const SizedBox(height: 12),
                _Input(
                  controller: _descCtrl,
                  label: 'Descripción',
                  hint: 'Ej. 450 paquetes de tortillas',
                  maxLines: 2,
                  textCapitalization: TextCapitalization.sentences,
                ),
                const SizedBox(height: 22),
                const Text.rich(
                  TextSpan(
                    style: TextStyle(
                      color: AppColors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                    children: [
                      TextSpan(text: 'Montos'),
                      TextSpan(
                        text: ' *',
                        style: TextStyle(color: AppColors.expense),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Llena solo lo que aplique. Subtotal, ISV y total se calculan solos.',
                  style: TextStyle(color: AppColors.panelMuted, fontSize: 13),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _Money(
                        controller: _taxed15Ctrl,
                        label: 'Monto Gravado 15%',
                        requiredMark: true,
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _Money(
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
                      child: _Money(
                        controller: _exemptCtrl,
                        label: 'Monto Exento',
                        requiredMark: true,
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _Money(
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
                      child: _ReadOnlyMoney(
                        label: 'Subtotal',
                        requiredMark: true,
                        cents: _subtotalCents,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _ReadOnlyMoney(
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
                      child: _ReadOnlyMoney(
                        label: 'ISV 18%',
                        cents: _isv18Cents,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _ReadOnlyMoney(
                        label: 'Total',
                        requiredMark: true,
                        cents: _liveTotal,
                        highlight: true,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Material(
                  color: AppColors.panelCard,
                  borderRadius: BorderRadius.circular(14),
                  child: SwitchListTile(
                    value: _isPayable,
                    onChanged: (v) => setState(() {
                      _isPayable = v;
                      if (!v) _dueDate = null;
                    }),
                    activeThumbColor: AppColors.white,
                    activeTrackColor: AppColors.pending,
                    title: const Text(
                      'Cobro pendiente',
                      style: TextStyle(
                        color: AppColors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: const Text(
                      'Aparece en «Cobro pendiente» hasta marcarlo cobrado.',
                      style: TextStyle(
                        color: AppColors.panelMuted,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
                if (_isPayable) ...[
                  const SizedBox(height: 12),
                  Material(
                    color: AppColors.panelCard,
                    borderRadius: BorderRadius.circular(14),
                    child: ListTile(
                      title: Text(
                        _dueDate == null
                            ? 'Fecha a cobrar'
                            : 'Cobrar antes: ${DateFormat('dd/MM/yyyy').format(_dueDate!)}',
                        style: TextStyle(
                          color: _dueDate == null
                              ? AppColors.panelMuted
                              : AppColors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: const Text(
                        'Para recordatorios y facturas vencidas',
                        style: TextStyle(
                          color: AppColors.panelMuted,
                          fontSize: 13,
                        ),
                      ),
                      trailing: const Icon(
                        Icons.event_available_outlined,
                        color: AppColors.pending,
                      ),
                      onTap: _pickDueDate,
                    ),
                  ),
                ],
                const SizedBox(height: 22),
                const Text.rich(
                  TextSpan(
                    style: TextStyle(
                      color: AppColors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                    children: [
                      TextSpan(text: 'Factura / comprobante'),
                      TextSpan(
                        text: ' *',
                        style: TextStyle(color: AppColors.expense),
                      ),
                    ],
                  ),
                ),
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
                    foregroundColor: const Color(0xFF3DDC97),
                  ),
                  child: const Text('Usar foto de prueba'),
                ),
                if (_pickedLabel != null) ...[
                  const SizedBox(height: 8),
                  _FileChip(
                    label: _pickedLabel!,
                    bytes: _pickedBytes,
                    onClear: () => setState(() {
                      _pickedLabel = null;
                      _pickedBytes = null;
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
                _Input(
                  controller: _notesCtrl,
                  label: 'Notas (opcional)',
                  hint: 'Detalle extra',
                  maxLines: 2,
                  textCapitalization: TextCapitalization.sentences,
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: (!canIncome || _saving)
                      ? null
                      : businessesAsync.maybeWhen(
                          data: (b) =>
                              () => _submit(b),
                          orElse: () => null,
                        ),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF1F8A4C),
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

class _DestinoBanner extends StatelessWidget {
  const _DestinoBanner({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.panelCard,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color(0xFF1F8A4C).withValues(alpha: 0.5),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            const Icon(
              Icons.table_chart_outlined,
              color: Color(0xFF3DDC97),
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Pestaña: $label',
                    style: const TextStyle(
                      color: AppColors.white,
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 2),
                  const Text(
                    'Archivo Sheets del negocio → pestaña del mes',
                    style: TextStyle(color: AppColors.panelMuted, fontSize: 12),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(color: Color(0xFFAEAEB2), fontSize: 14),
    );
  }
}

class _Input extends StatelessWidget {
  const _Input({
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Label(label),
        const SizedBox(height: 8),
        TextFormField(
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
          ),
        ),
      ],
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text, {this.requiredMark = false});
  final String text;
  final bool requiredMark;

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        style: const TextStyle(color: Color(0xFFAEAEB2), fontSize: 14),
        children: [
          TextSpan(text: text),
          if (requiredMark)
            const TextSpan(
              text: ' *',
              style: TextStyle(color: AppColors.expense),
            ),
        ],
      ),
    );
  }
}

class _Money extends StatelessWidget {
  const _Money({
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _FieldLabel(label, requiredMark: requiredMark),
        const SizedBox(height: 8),
        TextFormField(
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

class _ReadOnlyMoney extends StatelessWidget {
  const _ReadOnlyMoney({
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
    final value = NumberFormat.currency(
      symbol: 'L ',
      decimalDigits: 2,
    ).format(cents / 100);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _FieldLabel(label, requiredMark: requiredMark),
        const SizedBox(height: 8),
        DecoratedBox(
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
                  color: highlight ? AppColors.income : AppColors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: highlight ? 16 : 15,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _BizPicker extends StatelessWidget {
  const _BizPicker({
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
        for (final b in businesses) ...[
          Expanded(
            child: Material(
              color: selectedId == b.id
                  ? AppColors.panelChip
                  : AppColors.panelCard,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                onTap: () => onChanged(b.id),
                borderRadius: BorderRadius.circular(14),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Center(
                    child: Text(
                      b.name,
                      style: TextStyle(
                        color: selectedId == b.id
                            ? AppColors.white
                            : AppColors.panelMuted,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (b != businesses.last) const SizedBox(width: 10),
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
      color: const Color(0xFF1F8A4C).withValues(alpha: 0.22),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 22),
          child: Column(
            children: [
              Icon(icon, color: const Color(0xFF3DDC97), size: 28),
              const SizedBox(height: 8),
              Text(
                label,
                style: const TextStyle(
                  color: Color(0xFF3DDC97),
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
  const _FileChip({required this.label, required this.onClear, this.bytes});

  final String label;
  final Uint8List? bytes;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final hasImage = bytes != null && bytes!.isNotEmpty;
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
            : const Icon(Icons.image_outlined, color: AppColors.white),
        title: Text(label, style: const TextStyle(color: AppColors.white)),
        trailing: IconButton(
          onPressed: onClear,
          icon: const Icon(Icons.close, color: AppColors.panelMuted),
        ),
      ),
    );
  }
}
