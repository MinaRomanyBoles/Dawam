import 'package:dawam/core/network/app_failure.dart';
import 'package:dawam/features/reviews/domain/correction_instant.dart';
import 'package:dawam/features/reviews/domain/review_models.dart';
import 'package:dawam/features/reviews/domain/review_repository.dart';

class ScriptedReviewRepository implements ReviewRepository {
  ScriptedReviewRepository({required this.detail, this.failure});

  ReviewDetail detail;
  AppFailure? failure;
  DateTime? lastLocalDate;
  String? lastHm;
  Duration? lastOffset;
  String? lastReason;
  int? lastVersion;
  DateTime? lastUtc;

  @override
  Future<MonthSummary> monthSummary(
    String companyId,
    String employeeId, {
    String? month,
  }) async {
    return const MonthSummary(
      recordedMinutes: 0,
      presentDays: 0,
      lateMinutes: 0,
    );
  }

  @override
  Future<List<ReviewDetail>> listHistory(
    String companyId,
    String employeeId,
  ) async => [detail];

  @override
  Future<ReviewDetail> loadPunch(String companyId, String punchId) async =>
      detail;

  @override
  Future<ReviewDetail> load(String companyId, String reviewId) async => detail;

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
    lastLocalDate = localDate;
    lastHm = newExitHm;
    lastOffset = chosenOffset;
    lastReason = reason;
    lastVersion = expectedVersion;
    final error = failure;
    if (error != null) {
      throw error;
    }
    final resolved = CorrectionInstant.resolve(
      workday: detail.workday,
      localDate: localDate,
      hm: newExitHm,
      chosenOffset: chosenOffset,
    );
    lastUtc = resolved.utc;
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
    lastReason = reason;
  }

  @override
  Future<void> resolve({
    required String companyId,
    required String reviewId,
    required Map<String, dynamic> decision,
    required String reason,
  }) async {
    lastReason = reason;
  }
}

ReviewDetail overnightMarchDetail() {
  return ReviewDetail(
    id: 'r-overnight',
    employeeName: 'Test',
    employeeCode: 'DW-1',
    shiftLabel: '2026-03-31',
    checkInHm: '22:00',
    version: 1,
    workday: DateTime.utc(2026, 3, 31),
    candidateLocalDates: [DateTime.utc(2026, 3, 31), DateTime.utc(2026, 4, 1)],
    startsAtUtc: DateTime.utc(2026, 3, 31, 20),
    endsAtUtc: DateTime.utc(2026, 4, 1, 4),
    punchId: null,
    shiftId: 'shift-1',
    employeeId: 'emp-1',
  );
}

ReviewDetail dstOctoberDetail() {
  return ReviewDetail(
    id: 'r-dst',
    employeeName: 'Dst Emp',
    employeeCode: 'DW-DST',
    shiftLabel: '2026-10-29',
    checkInHm: '09:00',
    version: 1,
    workday: DateTime.utc(2026, 10, 29),
    candidateLocalDates: [DateTime.utc(2026, 10, 29)],
    startsAtUtc: DateTime.utc(2026, 10, 29, 6),
    endsAtUtc: DateTime.utc(2026, 10, 29, 15),
    punchId: null,
    shiftId: 'shift-dst',
    employeeId: 'emp-dst',
  );
}
