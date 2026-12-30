import '../../../core/network/rpc_client.dart';
import '../../../core/network/supabase_gateway.dart';
import '../../../core/time/cairo_time.dart';
import '../domain/dashboard_models.dart';
import '../domain/dashboard_repository.dart';

class SupabaseDashboardRepository implements DashboardRepository {
  SupabaseDashboardRepository(SupabaseGateway gateway)
    : _gateway = gateway,
      _rpc = RpcClient(gateway);

  final SupabaseGateway _gateway;
  final RpcClient _rpc;

  @override
  Future<DashboardSnapshot> read(String companyId, {String? branchId}) async {
    final data = await _rpc.rpc('read_dashboard', {
      'p_company_id': companyId,
      'p_branch_id': ?branchId,
    });
    final row = _rpc.asMap(data);
    final user = _gateway.requireClient().auth.currentUser;
    final metadata = user?.userMetadata ?? const <String, dynamic>{};
    final managerName =
        (metadata['full_name'] ?? metadata['display_name'] ?? user?.email ?? '')
            .toString();
    final recent = _rpc.asList(row['recent']);
    return DashboardSnapshot(
      managerName: managerName,
      companyName: row['company_name']?.toString() ?? '',
      branchName: row['scope_label']?.toString() ?? '',
      present: (row['present'] as num?)?.toInt() ?? 0,
      absent: (row['absent'] as num?)?.toInt() ?? 0,
      incomplete: (row['incomplete'] as num?)?.toInt() ?? 0,
      alertCount: (row['open_alerts'] as num?)?.toInt() ?? 0,
      reviewCount: (row['review_count'] as num?)?.toInt() ?? 0,
      updatedAt:
          DateTime.tryParse(row['generated_at']?.toString() ?? '')?.toUtc() ??
          DateTime.now().toUtc(),
      recent: recent.map((item) {
        final occurred = DateTime.tryParse(
          item['occurred_at']?.toString() ?? '',
        );
        return DashboardActivity(
          employeeName: item['employee_name']?.toString() ?? '',
          label: item['action']?.toString() ?? '',
          timeHm: occurred == null ? '' : CairoTime.formatHm(occurred.toUtc()),
        );
      }).toList(),
    );
  }
}
