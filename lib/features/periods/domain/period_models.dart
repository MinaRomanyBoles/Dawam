class PeriodCheck {
  const PeriodCheck({
    required this.branchId,
    required this.branchName,
    required this.monthLabel,
    required this.blockers,
    required this.ready,
    required this.closedMonths,
    this.previewVersion,
  });

  final String branchId;
  final String branchName;
  final String monthLabel;
  final List<String> blockers;
  final bool ready;
  final List<ClosedMonthSummary> closedMonths;
  final int? previewVersion;
}

class ClosedMonthSummary {
  const ClosedMonthSummary({
    required this.branchId,
    required this.monthLabel,
    required this.closedAt,
    required this.closedBy,
    required this.employeeCount,
    required this.punchCount,
    this.closureId,
    this.revision,
  });

  final String branchId;
  final String monthLabel;
  final DateTime closedAt;
  final String closedBy;
  final int employeeCount;
  final int punchCount;
  final String? closureId;
  final int? revision;
}
