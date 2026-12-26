import 'period_models.dart';

abstract class PeriodRepository {
  Future<List<PeriodCheck>> check(String companyId, String month);
  Future<void> close({
    required String companyId,
    required String branchId,
    required String month,
    required int previewVersion,
  });
  Future<ClosedMonthSummary> closedRecord({
    required String companyId,
    required String branchId,
    required String month,
  });
  Future<void> reopen({
    required String companyId,
    required String branchId,
    required String month,
    required String closureId,
    required int expectedRevision,
    required String reason,
  });
}
