import 'package:uuid/uuid.dart';

import '../../../core/network/rpc_client.dart';
import '../../../core/network/supabase_gateway.dart';
import '../domain/report_models.dart';
import '../domain/report_repository.dart';

class SupabaseReportRepository implements ReportRepository {
  SupabaseReportRepository(SupabaseGateway gateway) : _rpc = RpcClient(gateway);

  final RpcClient _rpc;
  final Map<String, Map<String, dynamic>> _runFilters = {};

  @override
  Future<ReportRun?> readLast(String companyId, ReportFilters filters) async {
    final payload = _filters(filters);
    final data = await _rpc.rpc('read_last_report', {
      'p_company_id': companyId,
      'p_report_type': filters.kind,
      'p_filters': payload,
    });
    final row = _rpc.asMap(data);
    if (row['found'] != true) {
      return null;
    }
    return _loadRun(companyId, row['run_id'].toString(), payload, row);
  }

  @override
  Future<ReportRun> refresh(String companyId, ReportFilters filters) async {
    final payload = _filters(filters);
    final data = await _rpc.rpc('refresh_report', {
      'p_company_id': companyId,
      'p_report_type': filters.kind,
      'p_filters': payload,
      'p_request_id': const Uuid().v4(),
    });
    final refreshed = _rpc.asMap(data);
    if (refreshed['ok'] == false && refreshed['kept_previous'] == true) {
      final previous = await readLast(companyId, filters);
      if (previous != null) {
        return previous;
      }
    }
    final runId = refreshed['run_id']?.toString();
    if (runId == null) {
      final last = await readLast(companyId, filters);
      if (last != null) {
        return last;
      }
      throw StateError('Report refresh failed.');
    }
    return _loadRun(companyId, runId, payload, refreshed);
  }

  @override
  Future<String> exportCsv(String companyId, String runId) async {
    final filters = _runFilters[runId] ?? <String, dynamic>{};
    final data = await _rpc.rpc('export_csv', {
      'p_company_id': companyId,
      'p_run_id': runId,
      'p_filters': filters,
    });
    return data.toString();
  }

  Future<ReportRun> _loadRun(
    String companyId,
    String runId,
    Map<String, dynamic> filters,
    Map<String, dynamic> meta,
  ) async {
    _runFilters[runId] = filters;
    final rows = await _rpc.selectEq('report_rows', {
      'company_id': companyId,
      'run_id': runId,
    });
    rows.sort(
      (a, b) =>
          ((a['row_no'] as num?) ?? 0).compareTo((b['row_no'] as num?) ?? 0),
    );
    return ReportRun(
      id: runId,
      calculatedAt:
          DateTime.tryParse(meta['calculated_at']?.toString() ?? '')?.toUtc() ??
          DateTime.now().toUtc(),
      stale: meta['stale'] == true,
      rows: rows.map((item) {
        final payload = item['payload'] is Map
            ? Map<String, dynamic>.from(item['payload'] as Map)
            : item;
        return ReportRow(
          employeeName:
              payload['name']?.toString() ??
              payload['employee_name']?.toString() ??
              '',
          employeeCode: payload['employee_code']?.toString() ?? '',
          recorded: payload['recorded']?.toString() ?? '',
          late: payload['late']?.toString() ?? '',
          gaps: payload['gap']?.toString() ?? payload['gaps']?.toString() ?? '',
          shortfall: payload['shortfall']?.toString() ?? '',
          overtime:
              payload['after_shift']?.toString() ??
              payload['overtime']?.toString() ??
              '',
        );
      }).toList(),
    );
  }

  Map<String, dynamic> _filters(ReportFilters filters) => {
    'branch_id': ?filters.branchId,
    'department_id': ?filters.departmentId,
    'employee_id': ?filters.employeeId,
    'period': ?filters.period,
    'status': ?filters.status,
    'kind': filters.kind,
  };
}
