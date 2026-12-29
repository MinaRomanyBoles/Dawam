import 'employee_models.dart';

abstract class EmployeeRepository {
  Future<List<EmployeeSummary>> list(String companyId, {String query = ''});
  Future<EmployeeSummary> getById(String companyId, String employeeId);
  Future<CreatedEmployee> create({
    required String companyId,
    required String name,
    required String branchId,
    String? departmentId,
    required DateTime hireDate,
  });
  Future<String> resetPin(String companyId, String employeeId);
  Future<ImportPreview> previewImport({
    required String companyId,
    required String fileName,
    required List<int> bytes,
    String? defaultBranchId,
  });
  Future<List<ImportedEmployee>> commitImport({
    required String companyId,
    required String previewId,
    String? defaultBranchId,
  });
  Future<void> transfer({
    required String companyId,
    required String employeeId,
    required String branchId,
    required DateTime effectiveOn,
  });
  Future<void> terminate(String companyId, String employeeId);
  Future<void> rehire(String companyId, String employeeId, String branchId);
}
