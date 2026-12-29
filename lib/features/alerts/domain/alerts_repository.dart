import 'alert_models.dart';

abstract class AlertsRepository {
  Future<List<AlertItem>> list(String companyId, {String? branchId});
}
