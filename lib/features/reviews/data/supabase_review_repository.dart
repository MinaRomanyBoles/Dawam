import 'package:uuid/uuid.dart';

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
  final Map<String, String> _pendingRequestIds = {};

  @override
  Future<MonthSummary> monthSummary(
    String companyId,
    String employeeId, {
    String? month,
  }) async {
    final label =
        month ?? CairoTime.formatDate(DateTime.now().toUtc()).substring(0, 7);
    final row = _rpc.asMap(
      await _rpc.rpc('read_month_summary', {
        'p_company_id': companyId,
        'p_employee_id': employeeId,
        'p_month': label,
      }),
    );
    return MonthSummary(
      recordedMinutes: (row['recorded_minutes'] as num?)?.toInt() ?? 0,
      presentDays: (row['present_days'] as num?)?.toInt() ?? 0,
      lateMinutes: (row['late_minutes'] as num?)?.toInt() ?? 0,
    );
  }

  String? _sourcePunchId(String? sourceKey) {
    if (sourceKey == null || !sourceKey.contains(':')) {
      return null;
    }
    return sourceKey.split(':').last;
  }

  Future<Map<String, dynamic>?> _effectivePunch(
    String companyId,
    String punchId,
  ) async {
    final punches = await _rpc.selectEq('punches', {
      'company_id': companyId,
      'id': punchId,
    });
    if (punches.isEmpty) {
      return null;
    }
    final punch = Map<String, dynamic>.from(punches.first);
    final revisions = await _rpc.selectEq('punch_revisions', {
      'company_id': companyId,
      'punch_id': punchId,
    });
    revisions.sort(
      (a, b) => ((b['revision'] as num?) ?? 0).compareTo(
        (a['revision'] as num?) ?? 0,
      ),
    );
    if (revisions.isNotEmpty && revisions.first['voided'] == true) {
      return null;
    }
    if (revisions.isNotEmpty) {
      punch['action'] = revisions.first['effective_action'] ?? punch['action'];
      punch['occurred_at'] =
          revisions.first['occurred_at'] ?? punch['occurred_at'];
      punch['version'] = revisions.first['revision'] ?? punch['version'];
    }
    return punch;
  }

  @override
  Future<List<ReviewDetail>> listHistory(
    String companyId,
    String employeeId,
  ) async {
    final data = await _rpc.rpc('list_employee_punches', {
      'p_company_id': companyId,
      'p_employee_id': employeeId,
    });
    final rows = data is List
        ? _rpc.asList(data)
        : const <Map<String, dynamic>>[];
    return [
      for (final row in rows)
        ReviewDetail(
          id: row['id'].toString(),
          employeeName: '',
          employeeCode: '',
          shiftLabel: row['workday']?.toString() ?? '',
          checkInHm: row['action'] == 'IN'
              ? CairoTime.formatHm(
                  DateTime.parse(row['occurred_at'].toString()).toUtc(),
                )
              : '',
          checkOutHm: row['action'] == 'OUT'
              ? CairoTime.formatHm(
                  DateTime.parse(row['occurred_at'].toString()).toUtc(),
                )
              : null,
          version: (row['version'] as num?)?.toInt() ?? 1,
          workday:
              DateTime.tryParse(row['workday']?.toString() ?? '') ??
              DateTime.utc(1970),
          candidateLocalDates: [
            DateTime.tryParse(row['workday']?.toString() ?? '') ??
                DateTime.utc(1970),
          ],
          punchId: row['id']?.toString(),
          shiftId: row['shift_id']?.toString(),
          employeeId: employeeId,
          kind: 'history',
          targetAction: row['action']?.toString() ?? 'OUT',
          occurredAtUtc: DateTime.tryParse(
            row['occurred_at']?.toString() ?? '',
          )?.toUtc(),
        ),
    ];
  }

  @override
  Future<ReviewDetail> loadPunch(String companyId, String punchId) async {
    final punch = await _effectivePunch(companyId, punchId);
    if (punch == null) {
      throw const AppFailure(FailureKind.server, 'Punch not found.');
    }
    final employees = await _rpc.selectEq('employees', {
      'company_id': companyId,
      'id': punch['employee_id'],
    });
    final employee = employees.isEmpty ? <String, dynamic>{} : employees.first;
    final shifts = await _rpc.selectEq('shift_instances', {
      'company_id': companyId,
      'id': punch['shift_id'],
    });
    final shift = shifts.isEmpty ? <String, dynamic>{} : shifts.first;
    final workday =
        DateTime.tryParse(shift['workday']?.toString() ?? '') ??
        DateTime.utc(1970);
    final starts = DateTime.tryParse(
      shift['starts_at']?.toString() ?? '',
    )?.toUtc();
    final ends = DateTime.tryParse(shift['ends_at']?.toString() ?? '')?.toUtc();
    String hm(dynamic value) {
      final parsed = DateTime.tryParse(value?.toString() ?? '');
      if (parsed == null) {
        return '';
      }
      return CairoTime.formatHm(parsed.toUtc());
    }

    final action = punch['action']?.toString() ?? 'OUT';
    return ReviewDetail(
      id: punchId,
      employeeName: employee['name']?.toString() ?? '',
      employeeCode: employee['employee_code']?.toString() ?? '',
      shiftLabel: shift['workday']?.toString() ?? '',
      checkInHm: action == 'IN' ? hm(punch['occurred_at']) : '',
      checkOutHm: action == 'OUT' ? hm(punch['occurred_at']) : null,
      version: (punch['version'] as num?)?.toInt() ?? 1,
      workday: DateTime.utc(workday.year, workday.month, workday.day),
      candidateLocalDates: CorrectionInstant.candidateLocalDates(
        workday: workday,
        startsAtUtc: starts,
        endsAtUtc: ends,
      ),
      startsAtUtc: starts,
      endsAtUtc: ends,
      punchId: punchId,
      shiftId: shift['id']?.toString(),
      employeeId: punch['employee_id']?.toString(),
      kind: 'history',
      targetAction: action,
      occurredAtUtc: DateTime.tryParse(
        punch['occurred_at']?.toString() ?? '',
      )?.toUtc(),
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
    final kind = review['kind']?.toString() ?? 'missing_out';
    final boundId = _sourcePunchId(review['source_key']?.toString());
    final bound = boundId == null
        ? null
        : await _effectivePunch(companyId, boundId);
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

    final effective = <Map<String, dynamic>>[];
    for (final punch in punches) {
      final row = await _effectivePunch(companyId, punch['id'].toString());
      if (row != null) {
        effective.add(row);
      }
    }
    effective.sort((a, b) {
      final at =
          DateTime.tryParse(a['occurred_at']?.toString() ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
      final bt =
          DateTime.tryParse(b['occurred_at']?.toString() ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
      final byTime = at.compareTo(bt);
      if (byTime != 0) {
        return byTime;
      }
      final aIn = a['action'] == 'IN' ? 0 : 1;
      final bIn = b['action'] == 'IN' ? 0 : 1;
      if (aIn != bIn) {
        return aIn.compareTo(bIn);
      }
      return a['id'].toString().compareTo(b['id'].toString());
    });

    Map<String, dynamic>? inn;
    Map<String, dynamic>? out;
    Map<String, dynamic>? openInn;
    for (final punch in effective) {
      if (punch['action'] == 'IN') {
        openInn = punch;
      } else if (punch['action'] == 'OUT') {
        if (bound != null &&
            ((kind == 'missing_out' && openInn?['id'] == bound['id']) ||
                (kind == 'missing_in' && punch['id'] == bound['id']))) {
          inn = openInn;
          out = punch;
        } else if (bound == null) {
          inn = openInn;
          out = punch;
        }
        openInn = null;
      }
    }
    if (kind == 'missing_out' && bound != null) {
      inn = bound;
      if (out == null || out['id'] == null || inn['id'] != bound['id']) {
        out = null;
        for (var i = 0; i < effective.length; i++) {
          if (effective[i]['id'] == bound['id'] &&
              i + 1 < effective.length &&
              effective[i + 1]['action'] == 'OUT') {
            out = effective[i + 1];
          }
        }
      }
    }
    if (kind == 'missing_in' && bound != null) {
      out = bound;
      inn = null;
      for (var i = 0; i < effective.length; i++) {
        if (effective[i]['id'] == bound['id'] &&
            i > 0 &&
            effective[i - 1]['action'] == 'IN') {
          inn = effective[i - 1];
        }
      }
    }
    if (bound == null && openInn != null && kind == 'missing_out') {
      inn = openInn;
      out = null;
    }

    final days = await _rpc.selectEq('operational_days', {
      'company_id': companyId,
      'shift_id': review['shift_id'],
    });
    final dayVersion = days.isEmpty
        ? 1
        : (days.first['source_version'] as num?)?.toInt() ?? 1;
    final workday =
        DateTime.tryParse(shift['workday']?.toString() ?? '') ??
        DateTime.utc(1970);
    final starts = DateTime.tryParse(
      shift['starts_at']?.toString() ?? '',
    )?.toUtc();
    final ends = DateTime.tryParse(shift['ends_at']?.toString() ?? '')?.toUtc();
    final targetAction = kind == 'missing_in' ? 'IN' : 'OUT';
    final missingTarget = kind == 'missing_in' || kind == 'missing_out';
    final target = missingTarget
        ? (targetAction == 'IN' ? inn : out)
        : bound ?? (targetAction == 'IN' ? inn : out);
    return ReviewDetail(
      id: reviewId,
      employeeName: employee['name']?.toString() ?? '',
      employeeCode: employee['employee_code']?.toString() ?? '',
      shiftLabel: shift['workday']?.toString() ?? '',
      checkInHm: hm(inn?['occurred_at']),
      checkOutHm: out == null ? null : hm(out['occurred_at']),
      version:
          missingTarget &&
              ((kind == 'missing_out' && out == null) ||
                  (kind == 'missing_in' && inn == null))
          ? dayVersion
          : (target?['version'] as num?)?.toInt() ?? dayVersion,
      workday: DateTime.utc(workday.year, workday.month, workday.day),
      candidateLocalDates: CorrectionInstant.candidateLocalDates(
        workday: workday,
        startsAtUtc: starts,
        endsAtUtc: ends,
      ),
      startsAtUtc: starts,
      endsAtUtc: ends,
      punchId:
          missingTarget &&
              ((kind == 'missing_out' && out == null) ||
                  (kind == 'missing_in' && inn == null))
          ? null
          : target?['id']?.toString(),
      shiftId: shift['id']?.toString(),
      employeeId: shift['employee_id']?.toString(),
      kind: kind,
      targetAction: targetAction,
      occurredAtUtc: DateTime.tryParse(
        target?['occurred_at']?.toString() ?? '',
      )?.toUtc(),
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
    required ReviewDetail preview,
    bool voided = false,
    String? action,
  }) async {
    if (preview.kind == 'missing_schedule') {
      throw const AppFailure(
        FailureKind.conflict,
        'Resolve the missing schedule before adding a punch.',
        code: 'missing_schedule',
      );
    }
    final resolved = CorrectionInstant.resolve(
      workday: preview.workday,
      localDate: localDate,
      hm: newExitHm,
      chosenOffset: chosenOffset,
    );
    try {
      if (preview.punchId == null) {
        final requestId = _pendingRequestIds.putIfAbsent(
          '$reviewId:${preview.kind}:${preview.shiftId}:$expectedVersion',
          () => const Uuid().v4(),
        );
        await _rpc.rpc('manual_punch', {
          'p_company_id': companyId,
          'p_employee_id': preview.employeeId,
          'p_action': preview.targetAction,
          'p_occurred_at': resolved.utcIso,
          'p_reason': reason,
          'p_shift_id': preview.shiftId,
          'p_review_id': reviewId,
          'p_request_id': requestId,
          'p_expected_version': expectedVersion,
        });
        _pendingRequestIds.remove(
          '$reviewId:${preview.kind}:${preview.shiftId}:$expectedVersion',
        );
      } else {
        await _rpc.rpc('amend_punch', {
          'p_company_id': companyId,
          'p_punch_id': preview.punchId,
          'p_expected_version': expectedVersion,
          'p_action': action ?? preview.targetAction,
          'p_occurred_at': resolved.utcIso,
          'p_voided': voided,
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
    final saved = preview.kind == 'history' && preview.punchId != null
        ? await loadPunch(companyId, preview.punchId!)
        : await load(companyId, reviewId);
    final savedUtc = saved.occurredAtUtc;
    if (savedUtc == null ||
        savedUtc.toUtc().millisecondsSinceEpoch !=
            resolved.utc.toUtc().millisecondsSinceEpoch) {
      throw const AppFailure(
        FailureKind.server,
        'Saved instant did not match the UTC read-back.',
        code: 'utc_readback_mismatch',
      );
    }
    return resolved.utc;
  }

  @override
  Future<void> addMovement({
    required String companyId,
    required String employeeId,
    required String action,
    required DateTime localDate,
    required String hm,
    Duration? chosenOffset,
    required String reason,
  }) async {
    final resolved = CorrectionInstant.resolve(
      workday: localDate,
      localDate: localDate,
      hm: hm,
      chosenOffset: chosenOffset,
    );
    final requestId = const Uuid().v4();
    await _rpc.rpc('manual_punch', {
      'p_company_id': companyId,
      'p_employee_id': employeeId,
      'p_action': action,
      'p_occurred_at': resolved.utcIso,
      'p_reason': reason,
      'p_request_id': requestId,
    });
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
