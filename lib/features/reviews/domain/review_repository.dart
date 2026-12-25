import 'review_models.dart';

abstract class ReviewRepository {
  Future<MonthSummary> monthSummary(
    String companyId,
    String employeeId, {
    String? month,
  });
  Future<ReviewDetail> load(String companyId, String reviewId);
  Future<DateTime> amend({
    required String companyId,
    required String reviewId,
    required DateTime localDate,
    required String newExitHm,
    Duration? chosenOffset,
    required String reason,
    required int expectedVersion,
    required ReviewDetail preview,
  });
  Future<void> resolve({
    required String companyId,
    required String reviewId,
    required Map<String, dynamic> decision,
    required String reason,
  });
}
