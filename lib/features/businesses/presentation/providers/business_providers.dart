import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/services/firebase_bootstrap.dart';
import '../../../authentication/presentation/providers/auth_providers.dart';
import '../../data/demo_business_repository.dart';
import '../../data/firestore_business_repository.dart';
import '../../domain/entities/business.dart';
import '../../domain/repositories/business_repository.dart';

final businessRepositoryProvider = Provider<BusinessRepository>((ref) {
  final bootstrap = FirebaseBootstrap.current;
  if (bootstrap.isConfigured && !bootstrap.demoMode) {
    return FirestoreBusinessRepository();
  }
  return DemoBusinessRepository();
});

final businessesProvider = FutureProvider<List<Business>>((ref) async {
  final user = ref.watch(currentUserProvider);
  final companyId = user?.companyId ?? AppConstants.companyDemoId;
  return ref.watch(businessRepositoryProvider).listBusinesses(companyId);
});

/// Alcance seleccionado: null = todos los negocios.
class BusinessSelectionNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void selectAll() => state = null;

  void selectBusiness(String businessId) => state = businessId;
}

final businessSelectionProvider =
    NotifierProvider<BusinessSelectionNotifier, String?>(
  BusinessSelectionNotifier.new,
);

final selectedBusinessProvider = Provider<Business?>((ref) {
  final selectedId = ref.watch(businessSelectionProvider);
  final businesses = ref.watch(businessesProvider).asData?.value ?? const [];
  if (selectedId == null) return null;
  for (final business in businesses) {
    if (business.id == selectedId) return business;
  }
  return null;
});

final businessScopeLabelProvider = Provider<String>((ref) {
  final selected = ref.watch(selectedBusinessProvider);
  if (selected == null) return 'Todos los negocios';
  return selected.name;
});
