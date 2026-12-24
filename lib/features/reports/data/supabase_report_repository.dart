import 'package:uuid/uuid.dart';

import '../../../core/network/app_failure.dart';
import '../../../core/network/rpc_client.dart';
import '../../../core/network/supabase_gateway.dart';
import '../domain/report_models.dart';
import '../domain/report_repository.dart';

class SupabaseReportRepository implements ReportRepository {
  SupabaseReportRepository(SupabaseGateway gateway) : _rpc = RpcClient(gateway);

  final RpcClient _rpc;
  final Map<String, Map<String, dynamic>> _runFilters = {};

  String _kind(String kind) => kind == 'movements' ? 'punches' : kind;

  @override
  Future<ReportRun?> readLast(String companyId, ReportFilters filters) async {
    final payload = _filters(filters);
    final data = await _rpc.rpc('read_last_report', {
      'p_company_id': companyId,
      'p_report_type': _kind(filters.kind),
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
      'p_report_type': _kind(filters.kind),
      'p_filters': payload,
      'p_request_id': const Uuid().v4(),
    });
    final refreshed = _rpc.asMap(data);
    if (refreshed['ok'] == false) {
      throw const AppFailure(
        FailureKind.server,
        'Report refresh failed. The last successful result was kept.',
        code: 'refresh_failed',
      );
    }
    final runId = refreshed['run_id']?.toString();
    if (runId == null) {
      throw const AppFailure(
        FailureKind.server,
        'Report refresh failed.',
        code: 'refresh_failed',
      );
    }
    return _loadRun(companyId, runId, payload, refreshed);
  }

  @override
  Future<ReportRun?> readRun(
    String companyId,
    String runId,
    ReportFilters filters,
  ) {
    return _loadRun(companyId, runId, _filters(filters), const {});
  }

  @override
  Future<String> exportCsv(
    String companyId,
    String runId, {
    ReportFilters? filters,
  }) async {
    final payload = filters == null
        ? (_runFilters[runId] ?? <String, dynamic>{})
        : _filters(filters);
    final data = await _rpc.rpc('export_csv', {
      'p_company_id': companyId,
      'p_run_id': runId,
      'p_filters': payload,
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
    final rows = <Map<String, dynamic>>[];
    var offset = 0;
    const pageSize = 500;
    while (true) {
      final page = _rpc.asList(
        await _rpc.rpc('read_report_rows', {
          'p_company_id': companyId,
          'p_run_id': runId,
          'p_offset': offset,
          'p_limit': pageSize,
        }),
      );
      rows.addAll(page);
      if (page.length < pageSize) {
        break;
      }
      offset += page.length;
    }
    rows.sort(
      (a, b) =>
          ((a['row_no'] as num?) ?? 0).compareTo((b['row_no'] as num?) ?? 0),
    );
    final calculated = DateTime.tryParse(
      meta['calculated_at']?.toString() ?? '',
    )?.toUtc();
    return ReportRun(
      id: runId,
      calculatedAt:
          calculated ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      stale: meta['stale'] == true,
      filters: filters,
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
          recorded:
              payload['recorded']?.toString() ??
              payload['occurred_at']?.toString() ??
              '',
          late: payload['late']?.toString() ?? '',
          gaps: payload['gap']?.toString() ?? payload['gaps']?.toString() ?? '',
          shortfall: payload['shortfall']?.toString() ?? '',
          overtime:
              payload['after_shift']?.toString() ??
              payload['overtime']?.toString() ??
              payload['action']?.toString() ??
              '',
        );
      }).toList(),
    );
  }

  Map<String, dynamic> _filters(ReportFilters filters) => {
    'branch_id': ?filters.branchId,
    'department_id': ?filters.departmentId,
    'employee_id': ?filters.employeeId,
    'from': ?filters.from,
    'to': ?filters.to,
    'status': ?filters.status,
  };
}
