import 'package:flutter_test/flutter_test.dart';
import 'package:sistema_financiero/core/utils/money.dart';

void main() {
  test('centavos a unidades mayores', () {
    expect(1250.asMajorUnits, 12.5);
    expect(MoneyParser.toCents(12.5), 1250);
  });
}
