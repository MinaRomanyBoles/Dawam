import 'report_models.dart';

abstract class ReportRepository {
  Future<ReportRun?> readLast(String companyId, ReportFilters filters);
  Future<ReportRun> refresh(String companyId, ReportFilters filters);
  Future<ReportRun?> readRun(
    String companyId,
    String runId,
    ReportFilters filters,
  );
  Future<String> exportCsv(
    String companyId,
    String runId, {
    ReportFilters? filters,
  });
}
