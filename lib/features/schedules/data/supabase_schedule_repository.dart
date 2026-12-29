import '../../../core/network/app_failure.dart';
import '../../../core/network/rpc_client.dart';
import '../../../core/network/supabase_gateway.dart';
import '../../../core/time/cairo_time.dart';
import '../domain/schedule_models.dart';
import '../domain/schedule_repository.dart';

class SupabaseScheduleRepository implements ScheduleRepository {
  SupabaseScheduleRepository(SupabaseGateway gateway)
    : _rpc = RpcClient(gateway);

  final RpcClient _rpc;

  @override
  Future<ScheduleSummary> load(
    String companyId, {
    String? branchId,
    String? employeeId,
  }) async {
    final versions = await _rpc.select(
      'schedule_versions',
      companyId: companyId,
    );
    final todayKey = CairoTime.formatDate(DateTime.now().toUtc());
    Map<String, dynamic>? chosen;
    var chosenRank = -1;
    for (final row in versions) {
      final rowEmployee = row['employee_id']?.toString();
      final rowBranch = row['branch_id']?.toString();
      var rank = -1;
      if (employeeId != null && rowEmployee == employeeId) {
        rank = 3;
      } else if (rowEmployee == null &&
          branchId != null &&
          rowBranch == branchId) {
        rank = 2;
      } else if (rowEmployee == null && rowBranch == null) {
        rank = 1;
      }
      if (rank < 0) {
        continue;
      }
      final range = row['active_dates']?.toString() ?? '';
      final start = _rangeStart(range);
      final end = _rangeEnd(range);
      final coversToday =
          (start == null || start.compareTo(todayKey) <= 0) &&
          (end == null || todayKey.compareTo(end) < 0);
      if (!coversToday) {
        continue;
      }
      if (rank >= chosenRank) {
        chosen = row;
        chosenRank = rank;
      }
    }
    final pattern = chosen?['week_pattern'];
    final weekPattern = <String, Map<String, String>>{};
    final days = <ScheduleDay>[];
    Map<dynamic, dynamic>? day;
    if (pattern is Map) {
      for (var weekday = 1; weekday <= 7; weekday++) {
        final value = pattern['$weekday'] ?? pattern[weekday];
        if (value is Map) {
          final startHm = value['start']?.toString() ?? '09:00';
          final endHm = value['end']?.toString() ?? '17:00';
          weekPattern['$weekday'] = {'start': startHm, 'end': endHm};
          days.add(
            ScheduleDay(weekday: weekday, startHm: startHm, endHm: endHm),
          );
          day ??= value;
        }
      }
    }
    var rest = DateTime.friday;
    if (pattern is Map) {
      for (var weekday = 1; weekday <= 7; weekday++) {
        final value = pattern['$weekday'] ?? pattern[weekday];
        if (value == null) {
          rest = weekday;
          break;
        }
      }
    }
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
      effectiveOn: _rangeStart(chosen?['active_dates']?.toString() ?? '') ?? '',
      inherited:
          (employeeId != null && chosen?['employee_id'] == null) ||
          (branchId != null &&
              employeeId == null &&
              chosen?['branch_id'] == null),
      startHm: day is Map ? day['start']?.toString() ?? '09:00' : '09:00',
      endHm: day is Map ? day['end']?.toString() ?? '17:00' : '17:00',
      restWeekday: rest,
      days: days,
      weekPattern: weekPattern,
      sourceScope: chosen?['employee_id'] != null
          ? 'employee'
          : chosen?['branch_id'] != null
          ? 'branch'
          : 'company',
    );
  }

  @override
  Future<void> saveSchedule({
    required String companyId,
    required String startHm,
    required String endHm,
    required DateTime effectiveOn,
    String? branchId,
    String? employeeId,
    Map<String, Map<String, String>?>? weekPattern,
  }) async {
    final scopedEmployee = employeeId?.trim();
    final scopedBranch = branchId?.trim();
    if (employeeId != null &&
        (scopedEmployee == null || scopedEmployee.isEmpty)) {
      throw const AppFailure(
        FailureKind.validation,
        'Select at least one employee.',
        code: 'employee_required',
      );
    }
    if (branchId != null && (scopedBranch == null || scopedBranch.isEmpty)) {
      throw const AppFailure(
        FailureKind.validation,
        'Select a branch.',
        code: 'branch_required',
      );
    }
    final current = await load(
      companyId,
      branchId: scopedBranch,
      employeeId: scopedEmployee,
    );
    final pattern =
        weekPattern ??
        (current.weekPattern.isEmpty
            ? {
                for (final day in ['1', '2', '3', '4', '5'])
                  day: {'start': startHm, 'end': endHm},
              }
            : {
                for (final entry in current.weekPattern.entries)
                  entry.key: {'start': startHm, 'end': endHm},
              });
    try {
      await _rpc.rpc('save_schedule', {
        'p_company_id': companyId,
        'p_payload': {
          'start_on': effectiveOn.toIso8601String().split('T').first,
          'week_pattern': pattern,
          'branch_id': ?scopedBranch,
          'employee_id': ?scopedEmployee,
        },
      });
    } catch (error) {
      final text = error.toString();
      if (text.contains('period_closed')) {
        throw const AppFailure(
          FailureKind.conflict,
          'This month is closed for the branch.',
          code: 'period_closed',
        );
      }
      if (text.contains('schedule_conflict')) {
        throw const AppFailure(
          FailureKind.conflict,
          'This schedule overlaps an existing version.',
          code: 'schedule_conflict',
        );
      }
      if (text.contains('employee_required') ||
          text.contains('employee_scope') ||
          text.contains('employee_unassigned')) {
        throw const AppFailure(
          FailureKind.validation,
          'Select at least one employee.',
          code: 'employee_required',
        );
      }
      if (text.contains('branch_required') ||
          text.contains('branch_scope') ||
          text.contains('employee_branch_mismatch')) {
        throw const AppFailure(
          FailureKind.validation,
          'Select a valid branch.',
          code: 'branch_required',
        );
      }
      rethrow;
    }
  }

  @override
  Future<void> saveSchedulesBulk({
    required String companyId,
    required List<String> employeeIds,
    required String startHm,
    required String endHm,
    required DateTime effectiveOn,
    Map<String, Map<String, String>?>? weekPattern,
  }) async {
    if (employeeIds.isEmpty) {
      throw const AppFailure(
        FailureKind.validation,
        'Select at least one employee.',
        code: 'employee_required',
      );
    }
    if (employeeIds.length == 1) {
      await saveSchedule(
        companyId: companyId,
        startHm: startHm,
        endHm: endHm,
        effectiveOn: effectiveOn,
        employeeId: employeeIds.first,
        weekPattern: weekPattern,
      );
      return;
    }
    final current = await load(companyId, employeeId: employeeIds.first);
    final pattern =
        weekPattern ??
        (current.weekPattern.isEmpty
            ? {
                for (final day in ['1', '2', '3', '4', '5'])
                  day: {'start': startHm, 'end': endHm},
              }
            : {
                for (final entry in current.weekPattern.entries)
                  entry.key: {'start': startHm, 'end': endHm},
              });
    try {
      await _rpc.rpc('save_schedules_bulk', {
        'p_company_id': companyId,
        'p_payload': {
          'employee_ids': employeeIds,
          'start_on': effectiveOn.toIso8601String().split('T').first,
          'week_pattern': pattern,
        },
      });
    } catch (error) {
      final text = error.toString();
      if (text.contains('period_closed')) {
        throw const AppFailure(
          FailureKind.conflict,
          'This month is closed for the branch.',
          code: 'period_closed',
        );
      }
      if (text.contains('schedule_conflict')) {
        throw const AppFailure(
          FailureKind.conflict,
          'This schedule overlaps an existing version.',
          code: 'schedule_conflict',
        );
      }
      rethrow;
    }
  }

  @override
  Future<String?> saveException({
    required String companyId,
    required ScheduleException exception,
    required bool resolveConflict,
  }) async {
    var employeeId = exception.employeeId?.trim();
    if (exception.employeeId != null &&
        (employeeId == null || employeeId.isEmpty)) {
      throw const AppFailure(
        FailureKind.validation,
        'Select at least one employee.',
        code: 'employee_required',
      );
    }
    final branchId = exception.branchId?.trim();
    if (exception.branchId != null && (branchId == null || branchId.isEmpty)) {
      throw const AppFailure(
        FailureKind.validation,
        'Select a branch.',
        code: 'branch_required',
      );
    }
    final lookupName = exception.employeeName.trim();
    if (employeeId == null && lookupName.isNotEmpty) {
      final employees = await _rpc.select('employees', companyId: companyId);
      for (final row in employees) {
        if (row['name']?.toString() == lookupName ||
            row['employee_code']?.toString() == lookupName) {
          employeeId = row['id']?.toString();
          break;
        }
      }
    }
    try {
      await _rpc.rpc('save_exception', {
        'p_company_id': companyId,
        'p_payload': {
          'employee_id': employeeId,
          'branch_id': ?branchId,
          'kind': exception.kind,
          'workday': exception.from.toIso8601String().split('T').first,
          'from_on': exception.from.toIso8601String().split('T').first,
          'to_on': exception.to.toIso8601String().split('T').first,
          'resolve_conflict': resolveConflict,
          'reason': exception.kind,
          if (exception.shiftOverride != null)
            'shift_override': exception.shiftOverride,
        },
      });
      return null;
    } catch (error) {
      if (error.toString().contains('mission_conflict')) {
        return 'mission_conflict';
      }
      rethrow;
    }
  }

  @override
  Future<void> saveExceptionsBulk({
    required String companyId,
    required List<String> employeeIds,
    required ScheduleException exception,
    required bool resolveConflict,
  }) async {
    if (employeeIds.isEmpty || employeeIds.any((id) => id.trim().isEmpty)) {
      throw const AppFailure(
        FailureKind.validation,
        'Select at least one employee.',
        code: 'employee_required',
      );
    }
    try {
      await _rpc.rpc('save_exceptions_bulk', {
        'p_company_id': companyId,
        'p_payload': {
          'employee_ids': employeeIds,
          'kind': exception.kind,
          'workday': exception.from.toIso8601String().split('T').first,
          'from_on': exception.from.toIso8601String().split('T').first,
          'to_on': exception.to.toIso8601String().split('T').first,
          'resolve_conflict': resolveConflict,
          'reason': exception.kind,
          if (exception.shiftOverride != null)
            'shift_override': exception.shiftOverride,
        },
      });
    } catch (error) {
      if (error.toString().contains('mission_conflict')) {
        throw const AppFailure(
          FailureKind.conflict,
          'mission_conflict',
          code: 'mission_conflict',
        );
      }
      rethrow;
    }
  }

  String? _rangeStart(String range) {
    final match = RegExp(r'[\[\(](\d{4}-\d{2}-\d{2})').firstMatch(range);
    return match?.group(1);
  }

  String? _rangeEnd(String range) {
    final match = RegExp(r',(\d{4}-\d{2}-\d{2})[\]\)]').firstMatch(range);
    return match?.group(1);
  }
}
