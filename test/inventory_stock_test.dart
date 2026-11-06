import 'package:flutter_test/flutter_test.dart';
import 'package:sistema_financiero/features/inventory/data/inventory_repository.dart';
import 'package:sistema_financiero/features/inventory/domain/inventory_item.dart';

void main() {
  test(
    'Tortillería siembra maseca/agua/bolsas y entrada aumenta stock',
    () async {
      final repo = InventoryRepository();
      await repo.ensureTortilleriaSeed('company_demo_hn');

      final items = await repo
          .watchItems(
            companyId: 'company_demo_hn',
            businessId: InventoryBusinessIds.tortilleria,
          )
          .first;

      expect(items.length, greaterThanOrEqualTo(3));
      final maseca = items.firstWhere((e) => e.name == 'Maseca');

      final result = await repo.applyMovement(
        companyId: 'company_demo_hn',
        businessId: InventoryBusinessIds.tortilleria,
        itemId: maseca.id,
        type: InventoryMoveType.inbound,
        quantity: 25,
        reason: InventoryReasons.purchase,
        createdByUid: 'test',
      );

      expect(result.item.quantityOnHand, 25);
      expect(result.movementId, isNotEmpty);
      expect(result.moveQuantity, 25);
    },
  );

  test('Salida sin stock suficiente falla', () async {
    final repo = InventoryRepository();
    final item = await repo.createItem(
      companyId: 'company_demo_hn',
      businessId: InventoryBusinessIds.pepsi,
      name: 'Pollo',
      unit: 'lb',
      quantityOnHand: 2,
    );

    expect(
      () => repo.applyMovement(
        companyId: 'company_demo_hn',
        businessId: InventoryBusinessIds.pepsi,
        itemId: item.id,
        type: InventoryMoveType.outbound,
        quantity: 5,
        reason: InventoryReasons.kitchenUse,
        createdByUid: 'test',
      ),
      throwsA(isA<StateError>()),
    );
  });

  test('Ajuste fija stock absoluto', () async {
    final repo = InventoryRepository();
    final item = await repo.createItem(
      companyId: 'company_demo_hn',
      businessId: InventoryBusinessIds.pepsi,
      name: 'Arroz',
      unit: 'lb',
      quantityOnHand: 10,
    );

    final result = await repo.applyMovement(
      companyId: 'company_demo_hn',
      businessId: InventoryBusinessIds.pepsi,
      itemId: item.id,
      type: InventoryMoveType.adjust,
      quantity: 7,
      reason: InventoryReasons.adjust,
      createdByUid: 'admin',
      allowNegative: true,
    );

    expect(result.item.quantityOnHand, 7);
  });
}
