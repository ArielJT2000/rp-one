import 'package:flutter/services.dart';

/// Máscara CAI / No. factura: `000-001-01-00-213341`
/// Grupos: 3-3-2-2-6 dígitos (máx. 16).
class CaiInvoiceNumberFormatter extends TextInputFormatter {
  static const _groups = [3, 3, 2, 2, 6];
  static const maxDigits = 16;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    final limited = digits.length > maxDigits
        ? digits.substring(0, maxDigits)
        : digits;

    final buffer = StringBuffer();
    var i = 0;
    for (final size in _groups) {
      if (i >= limited.length) break;
      if (buffer.isNotEmpty) buffer.write('-');
      final end = (i + size).clamp(0, limited.length);
      buffer.write(limited.substring(i, end));
      i = end;
    }

    final text = buffer.toString();
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}
