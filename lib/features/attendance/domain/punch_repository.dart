import 'punch_models.dart';

abstract class PunchRepository {
  Future<PreparePunchResult> prepare({
    required String requestId,
    required String employeeCode,
    required String pin,
    required PunchAction action,
    String? branchToken,
  });

  Future<PunchReceipt> record({
    required String requestId,
    required String challenge,
    String? branchToken,
    LocationReading? location,
  });

  Future<PunchReceipt?> recover({
    required String requestId,
    required String employeeCode,
    required String pin,
    required PunchAction action,
  });
}
