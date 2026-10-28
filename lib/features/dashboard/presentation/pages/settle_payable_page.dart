import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/widgets/panel_nav.dart';
import '../../../authentication/presentation/providers/auth_providers.dart';
import '../../../receipts/domain/receipt_voucher.dart';
import '../../../receipts/presentation/providers/receipts_provider.dart';
import '../demo_panel_data.dart';
import '../panel_background.dart';

/// **Saldar por pagar** — paga (total o parcial) una compra a crédito / fiado.
class SettlePayablePage extends ConsumerStatefulWidget {
  const SettlePayablePage({super.key, this.preselectedReceiptId});

  final String? preselectedReceiptId;

  @override
  ConsumerState<SettlePayablePage> createState() => _SettlePayablePageState();
}

class _SettlePayablePageState extends ConsumerState<SettlePayablePage> {
  FinancePanelScope _filter = FinancePanelScope.all;
  String? _selectedId;
  bool _payFull = true;
  final _amountCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  final _picker = ImagePicker();
  String? _pickedLabel;
  Uint8List? _pickedBytes;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _selectedId = widget.preselectedReceiptId;
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  ReceiptVoucher? _selected(List<ReceiptVoucher> open) {
    final id = _selectedId;
    if (id == null) return null;
    for (final i in open) {
      if (i.id == id) return i;
    }
    return null;
  }

  int _parseCents(String raw) {
    final cleaned = raw.trim().replaceAll(',', '').replaceAll('L', '').trim();
    if (cleaned.isEmpty) return 0;
    final v = double.tryParse(cleaned);
    if (v == null) return 0;
    return (v * 100).round();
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
      _toast('No se pudo adjuntar: $e');
    }
  }

  Future<void> _submit(ReceiptVoucher entry) async {
    if (_saving) return;
    final amount = _payFull
        ? entry.remainingPayableCents
        : _parseCents(_amountCtrl.text);
    if (amount <= 0) {
      _toast('Indica un monto mayor a cero.');
      return;
    }
    if (amount > entry.remainingPayableCents) {
      _toast('El monto no puede superar el saldo por pagar.');
      return;
    }
    if (_pickedLabel == null ||
        _pickedBytes == null ||
        _pickedBytes!.isEmpty) {
      _toast('Adjunta el comprobante de pago.');
      return;
    }

    setState(() => _saving = true);
    try {
      final attachmentLabel = _pickedLabel;
      final attachmentBytes = _pickedBytes;
      final userNotes = _notesCtrl.text.trim();
      final user = ref.read(currentUserProvider);
      final companyId = user?.companyId ?? AppConstants.companyDemoId;
      final sync = ref.read(receiptSyncServiceProvider);

      // Guarda en el teléfono de inmediato; Storage/Sheets van en segundo plano.
      final updated = ref.read(receiptsProvider.notifier).applyPayablePayment(
            receiptId: entry.id,
            amountCents: amount,
            attachmentLabel: attachmentLabel,
            attachmentBytes: attachmentBytes,
            notes: userNotes.isEmpty ? null : userNotes,
          );

      if (!mounted) return;
      if (updated == null) {
        _toast('No se pudo aplicar el pago.');
        return;
      }

      final done = updated.remainingPayableCents <= 0;
      final remainingLabel = formatLempiras(updated.remainingPayableCents);
      final sheetNotes = done
          ? (userNotes.isEmpty ? null : userNotes)
          : [
              'Saldo por saldar: $remainingLabel',
              if (userNotes.isNotEmpty) userNotes else 'Abono parcial',
            ].join(' · ');

      // ignore: discarded_futures
      () async {
        try {
          if (attachmentBytes != null && attachmentBytes.isNotEmpty) {
            await sync.uploadAttachment(
              companyId: companyId,
              receiptId: 'pago_${entry.id}',
              fileName: attachmentLabel ?? 'comprobante_pago.jpg',
              bytes: attachmentBytes,
              isPdf: false,
            );
          }
          await sync.updatePayableStatusOnSheet(
            receiptId: entry.id,
            invoiceDate: entry.invoiceDate,
            businessId: entry.businessId,
            businessName: entry.businessName,
            settled: done,
            notes: sheetNotes,
            remainingLabel: done ? null : remainingLabel,
          );
        } catch (e) {
          debugPrint('sync payable background: $e');
        }
      }();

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
            icon: Icon(
              done ? Icons.check_circle : Icons.account_balance_wallet_outlined,
              color: done ? AppColors.income : AppColors.pending,
              size: 48,
            ),
            title: Text(
              done ? 'Crédito saldado' : 'Abono registrado',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
            content: Text(
              done
                  ? 'La compra a crédito quedó pagada.'
                  : 'Queda por saldar: $remainingLabel',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.panelMuted),
            ),
          );
        },
      );
      if (!mounted) return;
      context.go('/dashboard');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _toast(String m) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  @override
  Widget build(BuildContext context) {
    final open = ref.watch(openPayableExpensesProvider(_filter));
    if (_selectedId != null && open.every((i) => i.id != _selectedId)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _selectedId = null);
      });
    }
    final selected = _selected(open);

    return DecoratedBox(
      decoration: PanelBackground.decoration,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 36),
            children: [
              const Row(
                children: [
                  PanelBackButton(fallback: '/dashboard'),
                  Expanded(
                    child: Text(
                      'Saldar crédito',
                      style: TextStyle(
                        color: AppColors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              const Text(
                'Elige la compra a crédito, paga todo o un abono, y adjunta el comprobante.',
                style: TextStyle(color: AppColors.panelMuted, fontSize: 15),
              ),
              const SizedBox(height: 18),
              const Text(
                'Negocio',
                style: TextStyle(color: Color(0xFFAEAEB2), fontSize: 14),
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final s in FinancePanelScope.values) ...[
                      _Chip(
                        label: s.label,
                        selected: _filter == s,
                        onTap: () => setState(() {
                          _filter = s;
                          _selectedId = null;
                        }),
                      ),
                      const SizedBox(width: 8),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 22),
              Text(
                open.isEmpty
                    ? 'Sin compras por pagar'
                    : 'Selecciona la deuda (${open.length})',
                style: const TextStyle(
                  color: AppColors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              if (open.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Text(
                    'No hay saldos por pagar en este filtro.',
                    style: TextStyle(color: AppColors.panelMuted),
                  ),
                )
              else
                for (final item in open)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _SelectTile(
                      selected: item.id == _selectedId,
                      title: item.supplierName,
                      subtitle: [
                        item.businessName,
                        item.invoiceNumber.isEmpty
                            ? item.product
                            : item.invoiceNumber,
                        if (item.dueDate != null)
                          'Pagar: ${item.dueDate!.day.toString().padLeft(2, '0')}/${item.dueDate!.month.toString().padLeft(2, '0')}/${item.dueDate!.year}',
                      ].join(' · '),
                      remaining: formatLempiras(item.remainingPayableCents),
                      total: formatLempiras(item.totalCents),
                      paidHint: item.paidCents > 0
                          ? 'Ya pagado: ${formatLempiras(item.paidCents)}'
                          : null,
                      onTap: () => setState(() {
                        _selectedId = item.id;
                        _payFull = true;
                        _amountCtrl.clear();
                      }),
                    ),
                  ),
              if (selected != null) ...[
                const SizedBox(height: 18),
                const Text(
                  'Monto a pagar',
                  style: TextStyle(
                    color: AppColors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _ModeChip(
                        label: 'Todo el saldo',
                        selected: _payFull,
                        onTap: () => setState(() {
                          _payFull = true;
                          _amountCtrl.clear();
                        }),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _ModeChip(
                        label: 'Pago parcial',
                        selected: !_payFull,
                        onTap: () => setState(() {
                          _payFull = false;
                          _amountCtrl.clear();
                        }),
                      ),
                    ),
                  ],
                ),
                if (!_payFull) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: _amountCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                    ],
                    style: const TextStyle(color: AppColors.white),
                    decoration: InputDecoration(
                      labelText: 'Monto del abono',
                      hintText: 'Ej. 1500',
                      hintStyle: const TextStyle(color: AppColors.panelMuted),
                      labelStyle: const TextStyle(color: AppColors.panelMuted),
                      prefixText: 'L ',
                      prefixStyle: const TextStyle(color: AppColors.white),
                      filled: true,
                      fillColor: AppColors.panelCard,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ] else
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      'Se pagará ${formatLempiras(selected.remainingPayableCents)}',
                      style: const TextStyle(
                        color: AppColors.pending,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                const SizedBox(height: 18),
                const Text(
                  'Comprobante de pago (obligatorio)',
                  style: TextStyle(
                    color: AppColors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _pickPhoto(ImageSource.camera),
                        icon: const Icon(Icons.photo_camera_outlined),
                        label: const Text('Cámara'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.white,
                          side: const BorderSide(color: AppColors.outlineDark),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _pickPhoto(ImageSource.gallery),
                        icon: const Icon(Icons.photo_library_outlined),
                        label: const Text('Galería'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.white,
                          side: const BorderSide(color: AppColors.outlineDark),
                        ),
                      ),
                    ),
                  ],
                ),
                if (_pickedLabel != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Adjunto: $_pickedLabel',
                    style: const TextStyle(
                      color: AppColors.income,
                      fontSize: 13,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                TextField(
                  controller: _notesCtrl,
                  maxLines: 2,
                  style: const TextStyle(color: AppColors.white),
                  decoration: InputDecoration(
                    labelText: 'Notas (opcional)',
                    labelStyle: const TextStyle(color: AppColors.panelMuted),
                    filled: true,
                    fillColor: AppColors.panelCard,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: _saving ? null : () => _submit(selected),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.pending,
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
                      : Text(
                          _payFull
                              ? 'Saldar crédito completo'
                              : 'Registrar abono',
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

class _Chip extends StatelessWidget {
  const _Chip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.panelChip : Colors.transparent,
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(24),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: selected ? Colors.transparent : AppColors.outlineDark,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? AppColors.white : const Color(0xFFD1D1D6),
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

class _ModeChip extends StatelessWidget {
  const _ModeChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected
          ? AppColors.pending.withValues(alpha: 0.25)
          : AppColors.panelCard,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? AppColors.pending : AppColors.outlineDark,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? AppColors.pending : AppColors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

class _SelectTile extends StatelessWidget {
  const _SelectTile({
    required this.selected,
    required this.title,
    required this.subtitle,
    required this.remaining,
    required this.total,
    required this.onTap,
    this.paidHint,
  });

  final bool selected;
  final String title;
  final String subtitle;
  final String remaining;
  final String total;
  final String? paidHint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.panelCard,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? AppColors.pending : AppColors.outlineDark,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(
                selected
                    ? Icons.radio_button_checked
                    : Icons.radio_button_off,
                color: selected ? AppColors.pending : AppColors.panelMuted,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: AppColors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.panelMuted,
                        fontSize: 12,
                      ),
                    ),
                    if (paidHint != null)
                      Text(
                        paidHint!,
                        style: const TextStyle(
                          color: AppColors.income,
                          fontSize: 12,
                        ),
                      ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  const Text(
                    'Por saldar',
                    style: TextStyle(
                      color: AppColors.panelMuted,
                      fontSize: 11,
                    ),
                  ),
                  Text(
                    remaining,
                    style: const TextStyle(
                      color: AppColors.pending,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    'de $total',
                    style: const TextStyle(
                      color: AppColors.panelMuted,
                      fontSize: 11,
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
