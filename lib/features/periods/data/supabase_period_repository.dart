import '../../../core/network/app_failure.dart';
import '../../../core/network/rpc_client.dart';
import '../../../core/network/supabase_gateway.dart';
import '../../../core/time/cairo_time.dart';
import '../domain/period_models.dart';
import '../domain/period_repository.dart';

class SupabasePeriodRepository implements PeriodRepository {
  SupabasePeriodRepository(SupabaseGateway gateway) : _rpc = RpcClient(gateway);

  final RpcClient _rpc;

  String monthStart(String month) {
    final value = month.trim();
    if (RegExp(r'^\d{4}-\d{2}$').hasMatch(value)) {
      return '$value-01';
    }
    if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) {
      return '${value.substring(0, 7)}-01';
    }
    final cairo = CairoTime.formatDate(DateTime.now().toUtc());
    return '${cairo.substring(0, 7)}-01';
  }

  List<String> _normalizeBlockers(dynamic raw) {
    if (raw is! List) {
      return const [];
    }
    return raw.map((item) {
      if (item is Map) {
        final reason = item['reason']?.toString().trim() ?? 'blocked';
        final workday = item['workday']?.toString().trim();
        if (workday != null && workday.isNotEmpty) {
          return '$reason|$workday';
        }
        return reason;
      }
      return item.toString();
    }).toList();
  }

  bool _hasAlreadyClosed(List<String> blockers) => blockers.any(
    (item) => item == 'already_closed' || item.startsWith('already_closed|'),
  );

  @override
  Future<List<PeriodCheck>> check(String companyId, String month) async {
    final start = monthStart(month);
    final branches = await _rpc.select('branches', companyId: companyId);
    final periods = await _rpc.select('branch_periods', companyId: companyId);
    final closures = await _rpc.select('closures', companyId: companyId);
    final results = <PeriodCheck>[];
    for (final branch in branches.where((row) => row['archived_at'] == null)) {
      final chk = _rpc.asMap(
        await _rpc.rpc('check_close', {
          'p_company_id': companyId,
          'p_branch_id': branch['id'],
          'p_month_start': start,
        }),
      );
      if (chk['ok'] is! bool) {
        throw const AppFailure(
          FailureKind.server,
          'Close check did not return a verdict.',
          code: 'close_check_invalid',
        );
      }
      final closed = <ClosedMonthSummary>[];
      for (final period in periods) {
        if (period['branch_id'].toString() != branch['id'].toString()) {
          continue;
        }
        if (period['month_start']?.toString().substring(0, 7) !=
            start.substring(0, 7)) {
          continue;
        }
        for (final closure in closures) {
          if (closure['period_id'].toString() == period['id'].toString() &&
              closure['reopened_at'] == null) {
            final closedAt = DateTime.tryParse(
              closure['closed_at']?.toString() ?? '',
            )?.toUtc();
            if (closedAt == null) {
              continue;
            }
            closed.add(
              ClosedMonthSummary(
                branchId: branch['id'].toString(),
                monthLabel: start.substring(0, 7),
                closedAt: closedAt,
                closedBy: closure['closed_by']?.toString() ?? '',
                employeeCount: _snapshotCount(closure, 'employees'),
                punchCount: _snapshotCount(closure, 'punches'),
                closureId: closure['id']?.toString(),
                revision: (closure['revision'] as num?)?.toInt(),
              ),
            );
          }
        }
      }
      results.add(
        PeriodCheck(
          branchId: branch['id'].toString(),
          branchName: branch['name']?.toString() ?? '',
          monthLabel: start.substring(0, 7),
          blockers: _normalizeBlockers(chk['blockers']),
          ready: chk['ok'] == true,
          closedMonths: closed,
          previewVersion: (chk['source_version'] as num?)?.toInt(),
        ),
      );
    }
    return results;
  }

  int _snapshotCount(Map<String, dynamic> closure, String key) {
    final snapshot = closure['snapshot'];
    if (snapshot is Map && snapshot[key] is num) {
      return (snapshot[key] as num).toInt();
    }
    return 0;
  }

  @override
  Future<void> close({
    required String companyId,
    required String branchId,
    required String month,
    required int previewVersion,
  }) async {
    final start = monthStart(month);
    final preview = _rpc.asMap(
      await _rpc.rpc('check_close', {
        'p_company_id': companyId,
        'p_branch_id': branchId,
        'p_month_start': start,
      }),
    );
    if (preview['ok'] != true) {
      final blockers = _normalizeBlockers(preview['blockers']);
      if (_hasAlreadyClosed(blockers)) {
        throw const AppFailure(
          FailureKind.conflict,
          'This branch month is already closed.',
          code: 'already_closed',
        );
      }
      throw const AppFailure(
        FailureKind.conflict,
        'Month close was blocked by unresolved items.',
        code: 'close_blocked',
      );
    }
    final latest = (preview['source_version'] as num?)?.toInt();
    if (latest == null) {
      throw const AppFailure(
        FailureKind.server,
        'Period preview is missing.',
        code: 'period_missing',
      );
    }
    if (latest != previewVersion) {
      throw const AppFailure(
        FailureKind.conflict,
        'The month changed after the preview. Reload and try again.',
        code: 'version_conflict',
      );
    }
    late final Map<String, dynamic> closed;
    try {
      closed = _rpc.asMap(
        await _rpc.rpc('close_month', {
          'p_company_id': companyId,
          'p_branch_id': branchId,
          'p_month_start': start,
          'p_expected_version': previewVersion,
        }),
      );
    } catch (error) {
      final text = error.toString();
      if (text.contains('already_closed') ||
          text.contains('closures_one_active')) {
        throw const AppFailure(
          FailureKind.conflict,
          'This branch month is already closed.',
          code: 'already_closed',
        );
      }
      if (text.contains('version_conflict')) {
        throw const AppFailure(
          FailureKind.conflict,
          'The month changed after the preview. Reload and try again.',
          code: 'version_conflict',
        );
      }
      rethrow;
    }
    if (closed['ok'] != true) {
      final blockers = _normalizeBlockers(closed['blockers']);
      if (_hasAlreadyClosed(blockers)) {
        throw const AppFailure(
          FailureKind.conflict,
          'This branch month is already closed.',
          code: 'already_closed',
        );
      }
      throw const AppFailure(
        FailureKind.conflict,
        'Month close was blocked by unresolved items.',
        code: 'close_blocked',
      );
    }
    if (closed['closure_id'] == null || closed['revision'] == null) {
      throw const AppFailure(
        FailureKind.conflict,
        'Month close was refused.',
        code: 'close_refused',
      );
    }
    final record = await closedRecord(
      companyId: companyId,
      branchId: branchId,
      month: start.substring(0, 7),
    );
    if (record.closureId != closed['closure_id'].toString() ||
        record.revision != (closed['revision'] as num).toInt()) {
      throw const AppFailure(
        FailureKind.server,
        'Closed snapshot did not match the committed revision.',
        code: 'close_mismatch',
      );
    }
  }

  @override
  Future<ClosedMonthSummary> closedRecord({
    required String companyId,
    required String branchId,
    required String month,
  }) async {
    final start = monthStart(month);
    final periods = await _rpc.selectEq('branch_periods', {
      'company_id': companyId,
      'branch_id': branchId,
      'month_start': start,
    });
    if (periods.isEmpty) {
      throw const AppFailure(
        FailureKind.server,
        'Closed month was not found.',
        code: 'closure_missing',
      );
    }
    final closures = await _rpc.selectEq('closures', {
      'company_id': companyId,
      'period_id': periods.first['id'],
    });
    final active = closures.where((row) => row['reopened_at'] == null).toList()
      ..sort(
        (a, b) => ((b['revision'] as num?) ?? 0).compareTo(
          (a['revision'] as num?) ?? 0,
        ),
      );
    if (active.isEmpty) {
      throw const AppFailure(
        FailureKind.server,
        'No active closure revision.',
        code: 'closure_inactive',
      );
    }
    final closure = active.first;
    final closedAt = DateTime.tryParse(
      closure['closed_at']?.toString() ?? '',
    )?.toUtc();
    if (closedAt == null || closure['id'] == null) {
      throw const AppFailure(
        FailureKind.server,
        'Closure record is incomplete.',
        code: 'closure_incomplete',
      );
    }
    return ClosedMonthSummary(
      branchId: branchId,
      monthLabel: start.substring(0, 7),
      closedAt: closedAt,
      closedBy: closure['closed_by']?.toString() ?? '',
      employeeCount: _snapshotCount(closure, 'employees'),
      punchCount: _snapshotCount(closure, 'punches'),
      closureId: closure['id'].toString(),
      revision: (closure['revision'] as num?)?.toInt(),
    );
  }

  @override
  Future<void> reopen({
    required String companyId,
    required String branchId,
    required String month,
    required String closureId,
    required int expectedRevision,
    required String reason,
  }) async {
    if (reason.trim().isEmpty) {
      throw const AppFailure(
        FailureKind.validation,
        'A reopen reason is required.',
        code: 'reason_required',
      );
    }
    if (closureId.trim().isEmpty || expectedRevision <= 0) {
      throw const AppFailure(
        FailureKind.validation,
        'Closure revision must be loaded before reopening.',
        code: 'closure_missing',
      );
    }
    try {
      await _rpc.rpc('reopen_month', {
        'p_company_id': companyId,
        'p_closure_id': closureId.trim(),
        'p_reason': reason.trim(),
        'p_expected_revision': expectedRevision,
      });
    } catch (error) {
      final text = error.toString();
      if (text.contains('closure_inactive') || text.contains('closure_stale')) {
        throw const AppFailure(
          FailureKind.conflict,
          'This closure is no longer active. Reload and review the latest closure before reopening.',
          code: 'closure_stale',
        );
      }
      rethrow;
    }
  }
}
