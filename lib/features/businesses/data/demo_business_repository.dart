import '../../../core/services/demo_seed.dart';
import '../domain/entities/business.dart';
import '../domain/repositories/business_repository.dart';

class DemoBusinessRepository implements BusinessRepository {
  @override
  Future<Company?> getCompany(String companyId) async {
    if (companyId == DemoSeed.company.id) return DemoSeed.company;
    return null;
  }

  @override
  Future<List<Business>> listBusinesses(String companyId) async {
    return DemoSeed.businesses
        .where((b) => b.companyId == companyId && b.active)
        .toList();
  }

  @override
  Stream<List<Business>> watchBusinesses(String companyId) async* {
    yield await listBusinesses(companyId);
  }
}
