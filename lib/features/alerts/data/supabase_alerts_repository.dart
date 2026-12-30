import '../../../core/network/rpc_client.dart';
import '../../../core/network/supabase_gateway.dart';
import '../domain/alert_models.dart';
import '../domain/alerts_repository.dart';

class SupabaseAlertsRepository implements AlertsRepository {
  SupabaseAlertsRepository(SupabaseGateway gateway) : _rpc = RpcClient(gateway);

  final RpcClient _rpc;

  @override
  Future<List<AlertItem>> list(String companyId, {String? branchId}) async {
    final data = await _rpc.rpc('list_alert_details', {
      'p_company_id': companyId,
      'p_branch_id': ?branchId,
    });
    final rows = data is List
        ? _rpc.asList(data)
        : _rpc.asList(data is Map ? data['rows'] ?? data : data);
    return rows.map((row) {
      return AlertItem(
        id: row['id'].toString(),
        title: row['kind']?.toString() ?? '',
        detail: [
          row['employee_name'] ?? row['employee_code'] ?? '',
          row['branch_name'] ?? '',
          row['workday'] ?? '',
        ].where((item) => item.toString().trim().isNotEmpty).join(' • '),
        kind: row['kind']?.toString() ?? '',
        reviewId: row['review_id']?.toString(),
      );
    }).toList();
  }
}
