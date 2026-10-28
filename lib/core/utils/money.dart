import 'package:intl/intl.dart';

/// Dinero en centavos (enteros) para evitar errores de punto flotante.
extension MoneyCents on int {
  double get asMajorUnits => this / 100.0;

  String formatHnl({String locale = 'es_HN'}) {
    final formatter = NumberFormat.currency(
      locale: locale,
      symbol: 'L ',
      decimalDigits: 2,
    );
    return formatter.format(asMajorUnits);
  }
}

abstract final class MoneyParser {
  static int toCents(num majorUnits) => (majorUnits * 100).round();
}
