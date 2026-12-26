import 'org_models.dart';

abstract class OrganizationRepository {
  Future<List<CompanySummary>> listCompanies();
  Future<CompanySummary> createCompany({
    required String name,
    String? firstBranch,
    int? firstBranchRadiusM,
    String? department,
  });
  Future<List<BranchSummary>> listBranches(String companyId);
  Future<List<DepartmentSummary>> listDepartments(String companyId);
  Future<BranchSummary> saveBranch({
    required String companyId,
    String? branchId,
    required String name,
    double? latitude,
    double? longitude,
    int? verificationRadiusM,
    int? expectedVersion,
    List<String> departments = const [],
  });
}
