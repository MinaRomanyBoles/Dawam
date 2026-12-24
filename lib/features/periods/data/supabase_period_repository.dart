import '../../../core/network/rpc_client.dart';
import '../../../core/network/supabase_gateway.dart';
import '../domain/period_models.dart';
import '../domain/period_repository.dart';

class SupabasePeriodRepository implements PeriodRepository {
  SupabasePeriodRepository(SupabaseGateway gateway) : _rpc = RpcClient(gateway);

  final RpcClient _rpc;

  @override
  Future<List<PeriodCheck>> check(String companyId, String month) async {
    final monthStart = '$month-01';
    final branches = await _rpc.select('branches', companyId: companyId);
    final periods = await _rpc.select('branch_periods', companyId: companyId);
    final closures = await _rpc.select('closures', companyId: companyId);
    final results = <PeriodCheck>[];
    for (final branch in branches.where((row) => row['archived_at'] == null)) {
      final chk = _rpc.asMap(
        await _rpc.rpc('check_close', {
          'p_company_id': companyId,
          'p_branch_id': branch['id'],
          'p_month_start': monthStart,
        }),
      );
      final closed = <ClosedMonthSummary>[];
      for (final period in periods) {
        if (period['branch_id'].toString() != branch['id'].toString()) {
          continue;
        }
        for (final closure in closures) {
          if (closure['period_id'].toString() == period['id'].toString() &&
              closure['reopened_at'] == null) {
            closed.add(
              ClosedMonthSummary(
                branchId: branch['id'].toString(),
                monthLabel:
                    period['month_start']?.toString().substring(0, 7) ?? month,
                closedAt:
                    DateTime.tryParse(
                      closure['closed_at']?.toString() ?? '',
                    )?.toUtc() ??
                    DateTime.now().toUtc(),
                closedBy: closure['closed_by']?.toString() ?? '',
                employeeCount: 0,
                punchCount: 0,
              ),
            );
          }
        }
      }
      results.add(
        PeriodCheck(
          branchId: branch['id'].toString(),
          branchName: branch['name']?.toString() ?? '',
          monthLabel: month,
          blockers:
              (chk['blockers'] as List?)
                  ?.map((item) => item.toString())
                  .toList() ??
              const [],
          ready: chk['ok'] == true,
          closedMonths: closed,
        ),
      );
    }
    return results;
  }

  @override
  Future<void> close({
    required String companyId,
    required String branchId,
    required String month,
  }) async {
    final monthStart = '$month-01';
    await _rpc.rpc('check_close', {
      'p_company_id': companyId,
      'p_branch_id': branchId,
      'p_month_start': monthStart,
    });
    final periods = await _rpc.selectEq('branch_periods', {
      'company_id': companyId,
      'branch_id': branchId,
      'month_start': monthStart,
    });
    final version = periods.isEmpty ? null : periods.first['source_version'];
    await _rpc.rpc('close_month', {
      'p_company_id': companyId,
      'p_branch_id': branchId,
      'p_month_start': monthStart,
      'p_expected_version': version,
    });
  }

  @override
  Future<ClosedMonthSummary> closedRecord({
    required String companyId,
    required String branchId,
    required String month,
  }) async {
    final monthStart = '$month-01';
    final periods = await _rpc.selectEq('branch_periods', {
      'company_id': companyId,
      'branch_id': branchId,
      'month_start': monthStart,
    });
    if (periods.isEmpty) {
      return ClosedMonthSummary(
        branchId: branchId,
        monthLabel: month,
        closedAt: DateTime.now().toUtc(),
        closedBy: '',
        employeeCount: 0,
        punchCount: 0,
      );
    }
    final closures = await _rpc.selectEq('closures', {
      'company_id': companyId,
      'period_id': periods.first['id'],
    });
    closures.sort(
      (a, b) => ((b['revision'] as num?) ?? 0).compareTo(
        (a['revision'] as num?) ?? 0,
      ),
    );
    final closure = closures.isEmpty ? <String, dynamic>{} : closures.first;
    return ClosedMonthSummary(
      branchId: branchId,
      monthLabel: month,
      closedAt:
          DateTime.tryParse(closure['closed_at']?.toString() ?? '')?.toUtc() ??
          DateTime.now().toUtc(),
      closedBy: closure['closed_by']?.toString() ?? '',
      employeeCount: 0,
      punchCount: 0,
    );
  }

  @override
  Future<void> reopen({
    required String companyId,
    required String branchId,
    required String month,
    required String reason,
  }) async {
    final periods = await _rpc.selectEq('branch_periods', {
      'company_id': companyId,
      'branch_id': branchId,
      'month_start': '$month-01',
    });
    final closures = await _rpc.selectEq('closures', {
      'company_id': companyId,
      'period_id': periods.first['id'],
    });
    final open = closures.firstWhere(
      (row) => row['reopened_at'] == null,
      orElse: () => closures.first,
    );
    await _rpc.rpc('reopen_month', {
      'p_company_id': companyId,
      'p_closure_id': open['id'],
      'p_reason': reason,
    });
  }
}
