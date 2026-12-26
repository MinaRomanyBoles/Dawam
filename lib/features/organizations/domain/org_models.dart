class CompanySummary {
  const CompanySummary({
    required this.id,
    required this.name,
    required this.branchCount,
  });

  final String id;
  final String name;
  final int branchCount;
}

class BranchSummary {
  const BranchSummary({
    required this.id,
    required this.name,
    this.latitude,
    this.longitude,
    this.verificationRadiusM = 50,
    this.version = 1,
    this.employeeCount = 0,
    this.departments = const [],
  });

  final String id;
  final String name;
  final double? latitude;
  final double? longitude;
  final int verificationRadiusM;
  final int version;
  final int employeeCount;
  final List<String> departments;
}

class DepartmentSummary {
  const DepartmentSummary({
    required this.id,
    required this.branchId,
    required this.name,
  });

  final String id;
  final String branchId;
  final String name;
}
