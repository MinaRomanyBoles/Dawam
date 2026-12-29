class EmployeeSummary {
  const EmployeeSummary({
    required this.id,
    required this.code,
    required this.name,
    required this.branchName,
    this.branchId,
    this.departmentName,
    this.status = 'active',
    this.todayState,
  });

  final String id;
  final String code;
  final String name;
  final String branchName;
  final String? branchId;
  final String? departmentName;
  final String status;
  final String? todayState;
}

class ImportPreview {
  const ImportPreview({
    required this.previewId,
    required this.fileName,
    required this.validRows,
    required this.errors,
  });

  final String previewId;
  final String fileName;
  final int validRows;
  final List<ImportRowError> errors;

  bool get canCommit => errors.isEmpty && validRows > 0;
}

class ImportRowError {
  const ImportRowError({required this.row, required this.message});

  final int row;
  final String message;
}

class CreatedEmployee {
  const CreatedEmployee({required this.employee, required this.pinOnce});

  final EmployeeSummary employee;
  final String pinOnce;
}

class ImportedEmployee {
  const ImportedEmployee({
    required this.id,
    required this.code,
    required this.name,
  });

  final String id;
  final String code;
  final String name;
}
