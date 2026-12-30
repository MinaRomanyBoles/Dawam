import 'schedule_models.dart';

abstract class ScheduleRepository {
  Future<ScheduleSummary> load(
    String companyId, {
    String? branchId,
    String? employeeId,
  });
  Future<void> saveExceptionsBulk({
    required String companyId,
    required List<String> employeeIds,
    required ScheduleException exception,
    required bool resolveConflict,
  });
  Future<void> saveSchedule({
    required String companyId,
    required String startHm,
    required String endHm,
    required DateTime effectiveOn,
    String? branchId,
    String? employeeId,
    Map<String, Map<String, String>?>? weekPattern,
  });
  Future<void> saveSchedulesBulk({
    required String companyId,
    required List<String> employeeIds,
    required String startHm,
    required String endHm,
    required DateTime effectiveOn,
    Map<String, Map<String, String>?>? weekPattern,
  });
  Future<String?> saveException({
    required String companyId,
    required ScheduleException exception,
    required bool resolveConflict,
  });
}
