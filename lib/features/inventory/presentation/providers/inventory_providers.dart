import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../authentication/presentation/providers/auth_providers.dart';
import '../../data/inventory_repository.dart';
import '../../domain/inventory_item.dart';

final inventoryRepositoryProvider = Provider<InventoryRepository>((ref) {
  return InventoryRepository();
});

final inventoryBusinessIdProvider =
    NotifierProvider<InventoryBusinessIdNotifier, String>(
      InventoryBusinessIdNotifier.new,
    );

class InventoryBusinessIdNotifier extends Notifier<String> {
  @override
  String build() => InventoryBusinessIds.pepsi;

  void select(String businessId) {
    if (InventoryBusinessIds.isSupported(businessId)) {
      state = businessId;
    }
  }
}

final inventoryItemsProvider = StreamProvider<List<InventoryItem>>((ref) {
  final repo = ref.watch(inventoryRepositoryProvider);
  final businessId = ref.watch(inventoryBusinessIdProvider);
  final companyId = AppConstants.companyDemoId;

  if (businessId == InventoryBusinessIds.tortilleria) {
    Future.microtask(() => repo.ensureTortilleriaSeed(companyId));
  }

  return repo.watchItems(companyId: companyId, businessId: businessId);
});

final inventoryItemByIdProvider = Provider.family<InventoryItem?, String>((
  ref,
  itemId,
) {
  final items = ref.watch(inventoryItemsProvider).asData?.value ?? const [];
  for (final i in items) {
    if (i.id == itemId) return i;
  }
  return null;
});

final inventoryMovementsProvider =
    StreamProvider.family<List<InventoryMovement>, String>((ref, itemId) {
      final repo = ref.watch(inventoryRepositoryProvider);
      final businessId = ref.watch(inventoryBusinessIdProvider);
      return repo.watchMovements(
        companyId: AppConstants.companyDemoId,
        businessId: businessId,
        itemId: itemId,
      );
    });

/// Todos los movimientos del negocio seleccionado (tabla filtrable).
final inventoryAllMovementsProvider = StreamProvider<List<InventoryMovement>>((
  ref,
) {
  final repo = ref.watch(inventoryRepositoryProvider);
  final businessId = ref.watch(inventoryBusinessIdProvider);
  return repo.watchAllMovements(
    companyId: AppConstants.companyDemoId,
    businessId: businessId,
  );
});

/// Filtro de la tabla: null = todos.
final inventoryMoveFilterProvider =
    NotifierProvider<InventoryMoveFilterNotifier, InventoryMoveType?>(
      InventoryMoveFilterNotifier.new,
    );

class InventoryMoveFilterNotifier extends Notifier<InventoryMoveType?> {
  @override
  InventoryMoveType? build() => null;

  void select(InventoryMoveType? type) => state = type;
}

/// Tab del hub: movimientos (default) vs productos.
enum InventoryHubTab { movements, products }

final inventoryHubTabProvider =
    NotifierProvider<InventoryHubTabNotifier, InventoryHubTab>(
      InventoryHubTabNotifier.new,
    );

class InventoryHubTabNotifier extends Notifier<InventoryHubTab> {
  @override
  InventoryHubTab build() => InventoryHubTab.movements;

  void select(InventoryHubTab tab) => state = tab;
}

final inventoryActorProvider = Provider<(String uid, String? name)>((ref) {
  final user = ref.watch(currentUserProvider);
  return (user?.uid ?? 'local', user?.displayName ?? user?.email);
});
