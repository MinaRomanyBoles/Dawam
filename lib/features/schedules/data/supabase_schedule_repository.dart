import '../../../core/network/rpc_client.dart';
import '../../../core/network/supabase_gateway.dart';
import '../domain/schedule_models.dart';
import '../domain/schedule_repository.dart';

class SupabaseScheduleRepository implements ScheduleRepository {
  SupabaseScheduleRepository(SupabaseGateway gateway)
    : _rpc = RpcClient(gateway);

  final RpcClient _rpc;

  @override
  Future<ScheduleSummary> load(String companyId, {String? branchId}) async {
    final versions = await _rpc.select(
      'schedule_versions',
      companyId: companyId,
    );
    Map<String, dynamic>? chosen;
    for (final row in versions) {
      final matchesBranch = branchId == null
          ? row['branch_id'] == null
          : row['branch_id']?.toString() == branchId ||
                row['branch_id'] == null;
      if (matchesBranch && row['employee_id'] == null) {
        chosen = row;
        if (branchId != null && row['branch_id']?.toString() == branchId) {
          break;
        }
      }
    }
    final pattern = chosen?['week_pattern'];
    final day = pattern is Map ? pattern['1'] ?? pattern[1] : null;
    final branches = branchId == null
        ? const <Map<String, dynamic>>[]
        : await _rpc.selectEq('branches', {
            'company_id': companyId,
            'id': branchId,
          });
    return ScheduleSummary(
      branchName: branches.isEmpty
          ? ''
          : branches.first['name']?.toString() ?? '',
      effectiveOn: chosen?['created_at']?.toString().split('T').first ?? '',
      inherited: branchId != null && chosen?['branch_id'] == null,
      startHm: day is Map ? day['start']?.toString() ?? '09:00' : '09:00',
      endHm: day is Map ? day['end']?.toString() ?? '17:00' : '17:00',
      restWeekday: DateTime.friday,
    );
  }

  @override
  Future<void> saveSchedule({
    required String companyId,
    required String startHm,
    required String endHm,
    required DateTime effectiveOn,
  }) async {
    await _rpc.rpc('save_schedule', {
      'p_company_id': companyId,
      'p_payload': {
        'start_on': effectiveOn.toIso8601String().split('T').first,
        'week_pattern': {
          for (final day in ['1', '2', '3', '4', '5'])
            day: {'start': startHm, 'end': endHm},
        },
      },
    });
  }

  @override
  Future<String?> saveException({
    required String companyId,
    required ScheduleException exception,
    required bool resolveConflict,
  }) async {
    var employeeId = exception.employeeId;
    if (employeeId == null || employeeId.isEmpty) {
      final employees = await _rpc.select('employees', companyId: companyId);
      for (final row in employees) {
        if (row['name']?.toString() == exception.employeeName ||
            row['employee_code']?.toString() == exception.employeeName) {
          employeeId = row['id']?.toString();
          break;
        }
      }
    }
    var day = DateTime(
      exception.from.year,
      exception.from.month,
      exception.from.day,
    );
    final last = DateTime(
      exception.to.year,
      exception.to.month,
      exception.to.day,
    );
    try {
      while (!day.isAfter(last)) {
        await _rpc.rpc('save_exception', {
          'p_company_id': companyId,
          'p_payload': {
            'employee_id': employeeId,
            'kind': exception.kind,
            'workday': day.toIso8601String().split('T').first,
            'resolve_conflict': resolveConflict,
            'reason': exception.kind,
          },
        });
        day = day.add(const Duration(days: 1));
      }
      return null;
    } catch (error) {
      if (error.toString().contains('mission_conflict')) {
        return 'mission_conflict';
      }
      rethrow;
    }
  }
}
