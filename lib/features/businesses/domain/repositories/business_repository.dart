import '../entities/business.dart';

abstract class BusinessRepository {
  Future<Company?> getCompany(String companyId);
  Future<List<Business>> listBusinesses(String companyId);
  Stream<List<Business>> watchBusinesses(String companyId);
}
