class ReviewDetail {
  const ReviewDetail({
    required this.id,
    required this.employeeName,
    required this.employeeCode,
    required this.shiftLabel,
    required this.checkInHm,
    this.checkOutHm,
    required this.version,
    required this.workday,
    required this.candidateLocalDates,
    this.startsAtUtc,
    this.endsAtUtc,
    this.punchId,
    this.shiftId,
    this.employeeId,
    this.kind = 'missing_out',
    this.targetAction = 'OUT',
    this.occurredAtUtc,
  });

  final String id;
  final String employeeName;
  final String employeeCode;
  final String shiftLabel;
  final String checkInHm;
  final String? checkOutHm;
  final int version;
  final DateTime workday;
  final List<DateTime> candidateLocalDates;
  final DateTime? startsAtUtc;
  final DateTime? endsAtUtc;
  final String? punchId;
  final String? shiftId;
  final String? employeeId;
  final String kind;
  final String targetAction;
  final DateTime? occurredAtUtc;
}

class MonthSummary {
  const MonthSummary({
    required this.recordedMinutes,
    required this.presentDays,
    required this.lateMinutes,
  });

  final int recordedMinutes;
  final int presentDays;
  final int lateMinutes;
}
