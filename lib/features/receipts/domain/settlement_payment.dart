import 'dart:typed_data';

import 'package:equatable/equatable.dart';

/// Abono (parcial o total) contra un cobro pendiente o un gasto por pagar.
class SettlementPayment extends Equatable {
  const SettlementPayment({
    required this.id,
    required this.amountCents,
    required this.paidAt,
    this.attachmentLabel,
    this.attachmentBytes,
    this.attachmentUrl,
    this.notes,
  });

  final String id;
  final int amountCents;
  final DateTime paidAt;
  final String? attachmentLabel;
  final Uint8List? attachmentBytes;
  final String? attachmentUrl;
  final String? notes;

  @override
  List<Object?> get props => [
        id,
        amountCents,
        paidAt,
        attachmentLabel,
        attachmentBytes,
        attachmentUrl,
        notes,
      ];
}
