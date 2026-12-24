enum BranchSessionState { inactive, active, paused, expired }

class BranchSessionSnapshot {
  const BranchSessionSnapshot({
    required this.branchId,
    required this.branchName,
    required this.state,
    required this.continuous,
    required this.requiresQr,
    required this.requiresLocation,
    this.startedAt,
    this.qrPayload,
    this.qrIssued = false,
    this.qrIssuedAt,
  });

  final String branchId;
  final String branchName;
  final BranchSessionState state;
  final bool continuous;
  final bool requiresQr;
  final bool requiresLocation;
  final DateTime? startedAt;
  final String? qrPayload;
  final bool qrIssued;
  final DateTime? qrIssuedAt;

  bool get blocksCheckout => state == BranchSessionState.paused;
}
