class DashboardSnapshot {
  const DashboardSnapshot({
    required this.managerName,
    required this.companyName,
    required this.branchName,
    required this.present,
    required this.absent,
    required this.incomplete,
    required this.alertCount,
    required this.reviewCount,
    required this.updatedAt,
    required this.recent,
  });

  final String managerName;
  final String companyName;
  final String branchName;
  final int present;
  final int absent;
  final int incomplete;
  final int alertCount;
  final int reviewCount;
  final DateTime updatedAt;
  final List<DashboardActivity> recent;
}

class DashboardActivity {
  const DashboardActivity({
    required this.employeeName,
    required this.label,
    required this.timeHm,
  });

  final String employeeName;
  final String label;
  final String timeHm;
}
