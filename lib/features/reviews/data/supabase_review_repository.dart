import '../../../core/network/app_failure.dart';
import '../../../core/network/rpc_client.dart';
import '../../../core/network/supabase_gateway.dart';
import '../../../core/time/cairo_time.dart';
import '../domain/correction_instant.dart';
import '../domain/review_models.dart';
import '../domain/review_repository.dart';

class SupabaseReviewRepository implements ReviewRepository {
  SupabaseReviewRepository(SupabaseGateway gateway) : _rpc = RpcClient(gateway);

  final RpcClient _rpc;

  @override
  Future<MonthSummary> monthSummary(String companyId, String employeeId) async {
    final days = await _rpc.selectEq('operational_days', {
      'company_id': companyId,
      'employee_id': employeeId,
    });
    var recorded = 0;
    var late = 0;
    var present = 0;
    for (final day in days) {
      final recordedUs = (day['recorded'] as num?)?.toInt() ?? 0;
      recorded += recordedUs ~/ 60000000;
      late += ((day['late'] as num?)?.toInt() ?? 0) ~/ 60000000;
      if (recordedUs > 0) {
        present += 1;
      }
    }
    return MonthSummary(
      recordedMinutes: recorded,
      presentDays: present,
      lateMinutes: late,
    );
  }

  @override
  Future<ReviewDetail> load(String companyId, String reviewId) async {
    final reviews = await _rpc.selectEq('reviews', {
      'company_id': companyId,
      'id': reviewId,
    });
    if (reviews.isEmpty) {
      throw const AppFailure(FailureKind.server, 'Review not found.');
    }
    final review = reviews.first;
    final shifts = await _rpc.selectEq('shift_instances', {
      'company_id': companyId,
      'id': review['shift_id'],
    });
    final shift = shifts.isEmpty ? <String, dynamic>{} : shifts.first;
    final employees = await _rpc.selectEq('employees', {
      'company_id': companyId,
      'id': shift['employee_id'],
    });
    final employee = employees.isEmpty ? <String, dynamic>{} : employees.first;
    final punches = await _rpc.selectEq('punches', {
      'company_id': companyId,
      'shift_id': review['shift_id'],
    });
    String hm(dynamic value) {
      final parsed = DateTime.tryParse(value?.toString() ?? '');
      if (parsed == null) {
        return '';
      }
      return CairoTime.formatHm(parsed.toUtc());
    }

    Map<String, dynamic>? inn;
    Map<String, dynamic>? out;
    for (final punch in punches) {
      if (punch['action'] == 'IN') {
        inn = punch;
      }
      if (punch['action'] == 'OUT') {
        out = punch;
      }
    }
    final workday =
        DateTime.tryParse(shift['workday']?.toString() ?? '') ??
        DateTime.utc(1970);
    final starts = DateTime.tryParse(
      shift['starts_at']?.toString() ?? '',
    )?.toUtc();
    final ends = DateTime.tryParse(shift['ends_at']?.toString() ?? '')?.toUtc();
    return ReviewDetail(
      id: reviewId,
      employeeName: employee['name']?.toString() ?? '',
      employeeCode: employee['employee_code']?.toString() ?? '',
      shiftLabel: shift['workday']?.toString() ?? '',
      checkInHm: hm(inn?['occurred_at']),
      checkOutHm: out == null ? null : hm(out['occurred_at']),
      version: (out?['version'] as num?)?.toInt() ?? 1,
      workday: DateTime.utc(workday.year, workday.month, workday.day),
      candidateLocalDates: CorrectionInstant.candidateLocalDates(
        workday: workday,
        startsAtUtc: starts,
        endsAtUtc: ends,
      ),
      startsAtUtc: starts,
      endsAtUtc: ends,
      punchId: out?['id']?.toString(),
      shiftId: shift['id']?.toString(),
      employeeId: shift['employee_id']?.toString(),
      kind: review['kind']?.toString() ?? 'missing_out',
    );
  }

  @override
  Future<DateTime> amend({
    required String companyId,
    required String reviewId,
    required DateTime localDate,
    required String newExitHm,
    Duration? chosenOffset,
    required String reason,
    required int expectedVersion,
  }) async {
    final detail = await load(companyId, reviewId);
    final resolved = CorrectionInstant.resolve(
      workday: detail.workday,
      localDate: localDate,
      hm: newExitHm,
      chosenOffset: chosenOffset,
    );
    try {
      if (detail.punchId == null) {
        await _rpc.rpc('manual_punch', {
          'p_company_id': companyId,
          'p_employee_id': detail.employeeId,
          'p_action': 'OUT',
          'p_occurred_at': resolved.utcIso,
          'p_reason': reason,
          'p_shift_id': detail.shiftId,
        });
      } else {
        await _rpc.rpc('amend_punch', {
          'p_company_id': companyId,
          'p_punch_id': detail.punchId,
          'p_expected_version': expectedVersion == 0
              ? detail.version
              : expectedVersion,
          'p_action': 'OUT',
          'p_occurred_at': resolved.utcIso,
          'p_voided': false,
          'p_reason': reason,
        });
      }
    } catch (error) {
      final text = error.toString();
      if (text.contains('version')) {
        throw const AppFailure(
          FailureKind.conflict,
          'Version conflict.',
          code: 'version_conflict',
        );
      }
      if (text.contains('period_closed')) {
        throw const AppFailure(
          FailureKind.conflict,
          'Period closed.',
          code: 'period_closed',
        );
      }
      rethrow;
    }
    final saved = await load(companyId, reviewId);
    final readHm = saved.checkOutHm;
    if (readHm != resolved.cairoHm) {
      throw const AppFailure(
        FailureKind.server,
        'Saved time did not match Cairo read-back.',
        code: 'cairo_readback_mismatch',
      );
    }
    return resolved.utc;
  }

  @override
  Future<void> resolve({
    required String companyId,
    required String reviewId,
    required Map<String, dynamic> decision,
    required String reason,
  }) async {
    await _rpc.rpc('resolve_review', {
      'p_company_id': companyId,
      'p_review_id': reviewId,
      'p_decision': decision,
      'p_reason': reason,
    });
  }
}
