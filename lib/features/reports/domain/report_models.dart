class ReportFilters {
  const ReportFilters({
    this.branchId,
    this.departmentId,
    this.employeeId,
    this.period,
    this.from,
    this.to,
    this.status,
    this.kind = 'summary',
    this.runId,
  });

  final String? branchId;
  final String? departmentId;
  final String? employeeId;
  final String? period;
  final String? from;
  final String? to;
  final String? status;
  final String kind;
  final String? runId;
}

class ReportRun {
  const ReportRun({
    required this.id,
    required this.calculatedAt,
    required this.stale,
    required this.rows,
    this.filters = const {},
  });

  final String id;
  final DateTime calculatedAt;
  final bool stale;
  final List<ReportRow> rows;
  final Map<String, dynamic> filters;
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
    this.overtimeBefore = '',
    this.overtimeAfter = '',
    this.offDay = '',
    this.action,
    this.occurredAt,
    this.workday,
    this.status,
    this.partial = '',
    this.inside = '',
    this.early = '',
  });

  final String employeeName;
  final String employeeCode;
  final String recorded;
  final String late;
  final String gaps;
  final String shortfall;
  final String overtime;
  final String overtimeBefore;
  final String overtimeAfter;
  final String offDay;
  final String? action;
  final String? occurredAt;
  final String? workday;
  final String? status;
  final String partial;
  final String inside;
  final String early;
}
