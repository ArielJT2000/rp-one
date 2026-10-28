import 'package:flutter/material.dart';

import '../../domain/receipt_voucher.dart';

/// Miniatura del comprobante: imagen en memoria o icono PDF/placeholder.
class ReceiptThumbnail extends StatelessWidget {
  const ReceiptThumbnail({
    required this.receipt,
    this.size = 72,
    super.key,
  });

  final ReceiptVoucher receipt;
  final double size;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: size,
        height: size,
        child: receipt.hasImagePreview
            ? Image.memory(
                receipt.attachmentBytes!,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => _Fallback(
                  isPdf: receipt.isPdf,
                  size: size,
                ),
              )
            : _Fallback(isPdf: receipt.isPdf, size: size),
      ),
    );
  }
}

class _Fallback extends StatelessWidget {
  const _Fallback({required this.isPdf, required this.size});

  final bool isPdf;
  final double size;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFF2C2C2E),
      child: Center(
        child: Icon(
          isPdf ? Icons.picture_as_pdf : Icons.image_outlined,
          color: Colors.white70,
          size: size * 0.4,
        ),
      ),
    );
  }
}
