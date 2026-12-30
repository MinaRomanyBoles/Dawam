import 'dashboard_models.dart';

abstract class DashboardRepository {
  Future<DashboardSnapshot> read(String companyId, {String? branchId});
}
