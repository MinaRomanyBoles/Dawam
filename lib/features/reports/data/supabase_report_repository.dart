import 'package:uuid/uuid.dart';

import '../../../core/network/app_failure.dart';
import '../../../core/network/rpc_client.dart';
import '../../../core/network/supabase_gateway.dart';
import '../../../core/time/cairo_time.dart';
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
    final stored = row['filters'] is Map
        ? Map<String, dynamic>.from(row['filters'] as Map)
        : payload;
    return _loadRun(companyId, row['run_id'].toString(), stored, row);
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
  ) async {
    final meta = _rpc.asMap(
      await _rpc.rpc('read_report_run', {
        'p_company_id': companyId,
        'p_run_id': runId,
      }),
    );
    if (meta['found'] != true) {
      return null;
    }
    final stored = meta['filters'] is Map
        ? Map<String, dynamic>.from(meta['filters'] as Map)
        : _filters(filters);
    return _loadRun(companyId, runId, stored, meta);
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
        final punch = payload['action'] != null;
        return ReportRow(
          employeeName:
              payload['name']?.toString() ??
              payload['employee_name']?.toString() ??
              '',
          employeeCode: payload['employee_code']?.toString() ?? '',
          recorded: punch
              ? _cairoStamp(payload['occurred_at'])
              : _duration(payload['recorded']),
          late: punch
              ? payload['action']?.toString() ?? ''
              : _duration(payload['late']),
          gaps: punch
              ? payload['source']?.toString() ?? ''
              : _duration(payload['gap'] ?? payload['gaps']),
          shortfall: punch ? '' : _duration(payload['shortfall']),
          overtime: punch
              ? payload['workday']?.toString() ?? ''
              : _overtimeTotal(payload),
          overtimeBefore: punch ? '' : _duration(payload['before_shift'] ?? 0),
          overtimeAfter: punch ? '' : _duration(payload['after_shift'] ?? 0),
          offDay: punch ? '' : _duration(payload['off_day'] ?? 0),
          action: payload['action']?.toString(),
          occurredAt: payload['occurred_at']?.toString(),
          workday: payload['workday']?.toString(),
          status: payload['status']?.toString(),
          partial: punch
              ? ''
              : payload['partial'] == true
              ? 'partial'
              : '',
          inside: punch ? '' : _duration(payload['inside'] ?? 0),
          early: punch ? '' : _duration(payload['early'] ?? 0),
        );
      }).toList(),
    );
  }

  String _cairoStamp(dynamic value) {
    final parsed = DateTime.tryParse(value?.toString() ?? '');
    if (parsed == null) {
      return value?.toString() ?? '';
    }
    return '${CairoTime.formatDate(parsed.toUtc())} ${CairoTime.formatHm(parsed.toUtc())}';
  }

  String _overtimeTotal(Map<String, dynamic> payload) {
    final before = num.tryParse(payload['before_shift']?.toString() ?? '') ?? 0;
    final after =
        num.tryParse(
          (payload['after_shift'] ?? payload['overtime'])?.toString() ?? '',
        ) ??
        0;
    return _duration(before + after);
  }

  String _duration(dynamic value) {
    final micros = num.tryParse(value?.toString() ?? '');
    if (micros == null) {
      return value?.toString() ?? '';
    }
    final totalMinutes = (micros / 60000000).round();
    final hours = totalMinutes ~/ 60;
    final minutes = totalMinutes % 60;
    return '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}';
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
