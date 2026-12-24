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
  Future<DashboardSnapshot> read(String companyId) async {
    final data = await _rpc.rpc('read_dashboard', {'p_company_id': companyId});
    final row = _rpc.asMap(data);
    final companies = await _rpc.selectEq('companies', {'id': companyId});
    final branches = await _rpc.select('branches', companyId: companyId);
    final intervals = await _rpc.select('intervals', companyId: companyId);
    final reviews = await _rpc.select('reviews', companyId: companyId);
    final punches = await _rpc.select('punches', companyId: companyId);
    final employees = await _rpc.select('employees', companyId: companyId);
    final days = await _rpc.select('operational_days', companyId: companyId);
    final todayKey = CairoTime.formatDate(DateTime.now().toUtc());
    final user = _gateway.requireClient().auth.currentUser;
    final metadata = user?.userMetadata ?? const <String, dynamic>{};
    final managerName =
        (metadata['full_name'] ?? metadata['display_name'] ?? user?.email ?? '')
            .toString();
    final activeBranches = branches
        .where((branch) => branch['archived_at'] == null)
        .toList();
    punches.sort(
      (a, b) => (b['occurred_at']?.toString() ?? '').compareTo(
        a['occurred_at']?.toString() ?? '',
      ),
    );
    String nameFor(String? employeeId) {
      for (final employee in employees) {
        if (employee['id'].toString() == employeeId) {
          return employee['name']?.toString() ?? '';
        }
      }
      return '';
    }

    return DashboardSnapshot(
      managerName: managerName,
      companyName: companies.isEmpty
          ? ''
          : companies.first['name']?.toString() ?? '',
      branchName: activeBranches.isEmpty
          ? ''
          : activeBranches.first['name']?.toString() ?? '',
      present: intervals.where((item) => item['state'] == 'open').length,
      absent: days
          .where(
            (item) =>
                item['workday']?.toString() == todayKey &&
                item['status']?.toString() == 'absent',
          )
          .length,
      incomplete: intervals
          .where(
            (item) =>
                item['state'] == 'missing_in' || item['state'] == 'missing_out',
          )
          .length,
      alertCount: (row['open_alerts'] as num?)?.toInt() ?? 0,
      reviewCount: reviews.where((item) => item['status'] == 'open').length,
      updatedAt:
          DateTime.tryParse(row['generated_at']?.toString() ?? '')?.toUtc() ??
          DateTime.now().toUtc(),
      recent: punches.take(8).map((item) {
        final occurred = DateTime.tryParse(
          item['occurred_at']?.toString() ?? '',
        );
        final hm = occurred == null
            ? ''
            : '${occurred.toUtc().hour.toString().padLeft(2, '0')}:${occurred.toUtc().minute.toString().padLeft(2, '0')}';
        return DashboardActivity(
          employeeName: nameFor(item['employee_id']?.toString()),
          label: item['action']?.toString() ?? '',
          timeHm: hm,
        );
      }).toList(),
    );
  }
}
