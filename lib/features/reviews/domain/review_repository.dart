import 'review_models.dart';

abstract class ReviewRepository {
  Future<MonthSummary> monthSummary(
    String companyId,
    String employeeId, {
    String? month,
  });
  Future<ReviewDetail> load(String companyId, String reviewId);
  Future<List<ReviewDetail>> listHistory(String companyId, String employeeId);
  Future<ReviewDetail> loadPunch(String companyId, String punchId);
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
  });
  Future<void> addMovement({
    required String companyId,
    required String employeeId,
    required String action,
    required DateTime localDate,
    required String hm,
    Duration? chosenOffset,
    required String reason,
  });
  Future<void> resolve({
    required String companyId,
    required String reviewId,
    required Map<String, dynamic> decision,
    required String reason,
  });
}
