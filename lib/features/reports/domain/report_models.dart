class ReportFilters {
  const ReportFilters({
    this.branchId,
    this.departmentId,
    this.employeeId,
    this.period,
    this.status,
    this.kind = 'summary',
  });

  final String? branchId;
  final String? departmentId;
  final String? employeeId;
  final String? period;
  final String? status;
  final String kind;
}

class ReportRun {
  const ReportRun({
    required this.id,
    required this.calculatedAt,
    required this.stale,
    required this.rows,
  });

  final String id;
  final DateTime calculatedAt;
  final bool stale;
  final List<ReportRow> rows;
}

class ReportRow {
  const ReportRow({
    required this.employeeName,
    required this.employeeCode,
    required this.recorded,
    required this.late,
    required this.gaps,
    required this.shortfall,
    required this.overtime,
  });

  final String employeeName;
  final String employeeCode;
  final String recorded;
  final String late;
  final String gaps;
  final String shortfall;
  final String overtime;
}
