class ScheduleSummary {
  const ScheduleSummary({
    required this.branchName,
    required this.effectiveOn,
    required this.inherited,
    required this.startHm,
    required this.endHm,
    required this.restWeekday,
  });

  final String branchName;
  final String effectiveOn;
  final bool inherited;
  final String startHm;
  final String endHm;
  final int restWeekday;
}

class ScheduleException {
  const ScheduleException({
    required this.employeeName,
    required this.kind,
    required this.from,
    required this.to,
    this.employeeId,
  });

  final String employeeName;
  final String? employeeId;
  final String kind;
  final DateTime from;
  final DateTime to;
}
