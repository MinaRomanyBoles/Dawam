import 'schedule_models.dart';

abstract class ScheduleRepository {
  Future<ScheduleSummary> load(String companyId, {String? branchId});
  Future<void> saveSchedule({
    required String companyId,
    required String startHm,
    required String endHm,
    required DateTime effectiveOn,
  });
  Future<String?> saveException({
    required String companyId,
    required ScheduleException exception,
    required bool resolveConflict,
  });
}
