import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/widgets/panel_nav.dart';
import '../../../dashboard/presentation/demo_panel_data.dart';
import '../../../dashboard/presentation/panel_background.dart';
import '../../domain/receipt_voucher.dart';
import '../providers/receipts_provider.dart';

/// Detalle completo + vista previa de imagen (zoom) sin descargar.
class ReceiptDetailPage extends ConsumerWidget {
  const ReceiptDetailPage({required this.receiptId, super.key});

  final String receiptId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final receipt = ref.watch(receiptByIdProvider(receiptId));

    if (receipt == null) {
      return DecoratedBox(
        decoration: PanelBackground.decoration,
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Align(
                  alignment: Alignment.centerLeft,
                  child: PanelBackButton(fallback: '/comprobantes'),
                ),
                const Expanded(
                  child: Center(
                    child: Text(
                      'No se encontró este comprobante.',
                      style: TextStyle(color: Colors.white70),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final date = DateFormat('dd/MM/yyyy').format(receipt.invoiceDate);

    return DecoratedBox(
      decoration: PanelBackground.decoration,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              const Row(
                children: [
                  PanelBackButton(fallback: '/comprobantes'),
                  Expanded(
                    child: Text(
                      'Detalle del comprobante',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              _AttachmentPreview(receipt: receipt),
              const SizedBox(height: 20),
              _InfoCard(
                children: [
                  _Row('Grupo', 'Gastos'),
                  _Row('Negocio', receipt.businessName),
                  _Row('Área', receipt.area.labelEs),
                  _Row('Categoría', receipt.category.labelEs),
                  _Row('Proveedor', receipt.supplierName),
                  if (receipt.product.isNotEmpty)
                    _Row('Producto', receipt.product),
                  _Row('Fecha', date),
                  _Row('No. de Factura', receipt.invoiceNumber),
                  _Row('Forma de pago', receipt.paymentMethod.labelEs),
                  if (receipt.exemptCents > 0)
                    _Row('Valor Exento', formatLempiras(receipt.exemptCents)),
                  if (receipt.taxed15Cents > 0)
                    _Row(
                      'Gravado 15%',
                      formatLempiras(receipt.taxed15Cents),
                    ),
                  if (receipt.taxed18Cents > 0)
                    _Row(
                      'Gravado 18%',
                      formatLempiras(receipt.taxed18Cents),
                    ),
                  if (receipt.discountCents > 0)
                    _Row('Descuento', formatLempiras(receipt.discountCents)),
                  _Row(
                    'TOTAL FACTURA',
                    formatLempiras(receipt.totalCents),
                    emphasize: true,
                  ),
                  _Row('Archivo', receipt.attachmentLabel),
                ],
              ),
              if (receipt.attachmentUrl != null &&
                  receipt.attachmentUrl!.isNotEmpty) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () async {
                    final uri = Uri.tryParse(receipt.attachmentUrl!);
                    if (uri == null) return;
                    final ok = await launchUrl(
                      uri,
                      mode: LaunchMode.externalApplication,
                    );
                    if (!context.mounted) return;
                    if (!ok) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('No se pudo abrir el enlace'),
                        ),
                      );
                    }
                  },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Color(0xFF3A3A3C)),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  icon: const Icon(Icons.open_in_new),
                  label: const Text('Abrir imagen / PDF (URL)'),
                ),
              ],
              if (receipt.notes != null && receipt.notes!.isNotEmpty) ...[
                const SizedBox(height: 8),
                const Text(
                  'Notas',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                _InfoCard(
                  children: [
                    Text(
                      receipt.notes!,
                      style: const TextStyle(
                        color: Color(0xFFD1D1D6),
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 20),
              const Text(
                'Puedes revisar la imagen arriba (pellizca para ampliar). '
                'No hace falta descargar el archivo.',
                style: TextStyle(color: Color(0xFF8E8E93), fontSize: 13),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AttachmentPreview extends StatelessWidget {
  const _AttachmentPreview({required this.receipt});

  final ReceiptVoucher receipt;

  void _openFullscreen(BuildContext context) {
    if (!receipt.hasImagePreview) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _FullscreenImage(bytes: receipt.attachmentBytes!),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF1C1C1E),
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: receipt.hasImagePreview ? () => _openFullscreen(context) : null,
        borderRadius: BorderRadius.circular(18),
        child: SizedBox(
          height: 260,
          width: double.infinity,
          child: receipt.hasImagePreview
              ? Stack(
                  fit: StackFit.expand,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: InteractiveViewer(
                        minScale: 0.8,
                        maxScale: 4,
                        child: Image.memory(
                          receipt.attachmentBytes!,
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
                    const Positioned(
                      right: 12,
                      bottom: 12,
                      child: Chip(
                        avatar: Icon(Icons.zoom_in, size: 16),
                        label: Text('Ampliar'),
                        backgroundColor: Color(0xCC000000),
                        labelStyle: TextStyle(color: Colors.white, fontSize: 12),
                      ),
                    ),
                  ],
                )
              : Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        receipt.isPdf
                            ? Icons.picture_as_pdf
                            : Icons.image_not_supported_outlined,
                        color: Colors.white70,
                        size: 48,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        receipt.isPdf
                            ? 'Documento PDF\n${receipt.attachmentLabel}'
                            : 'Sin imagen para previsualizar',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Color(0xFFAEAEB2)),
                      ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}

class _FullscreenImage extends StatelessWidget {
  const _FullscreenImage({required this.bytes});

  final Uint8List bytes;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('Vista del comprobante'),
      ),
      body: Center(
        child: InteractiveViewer(
          minScale: 0.5,
          maxScale: 5,
          child: Image.memory(bytes, fit: BoxFit.contain),
        ),
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFF1C1C1E),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: children,
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.value, {this.emphasize = false});

  final String label;
  final String value;
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: const TextStyle(color: Color(0xFF8E8E93), fontSize: 14),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                color: Colors.white,
                fontSize: emphasize ? 17 : 15,
                fontWeight: emphasize ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
