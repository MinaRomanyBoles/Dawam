class ScheduleDay {
  const ScheduleDay({
    required this.weekday,
    required this.startHm,
    required this.endHm,
  });

  final int weekday;
  final String startHm;
  final String endHm;
}

class ScheduleSummary {
  const ScheduleSummary({
    required this.branchName,
    required this.effectiveOn,
    required this.inherited,
    required this.startHm,
    required this.endHm,
    required this.restWeekday,
    this.days = const [],
    this.weekPattern = const {},
  });

  final String branchName;
  final String effectiveOn;
  final bool inherited;
  final String startHm;
  final String endHm;
  final int restWeekday;
  final List<ScheduleDay> days;
  final Map<String, Map<String, String>> weekPattern;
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
