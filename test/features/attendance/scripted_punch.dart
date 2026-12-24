import 'package:dawam/core/network/app_failure.dart';
import 'package:dawam/features/attendance/domain/location_gateway.dart';
import 'package:dawam/features/attendance/domain/punch_models.dart';
import 'package:dawam/features/attendance/domain/punch_repository.dart';

class ScriptedPunchRepository implements PunchRepository {
  ScriptedPunchRepository({
    this.recordFailure,
    this.prepareFailure,
    this.recoverReceipt,
    this.requiresLocation = true,
    this.requiresQr = false,
  });

  AppFailure? recordFailure;
  AppFailure? prepareFailure;
  PunchReceipt? recoverReceipt;
  bool requiresLocation;
  bool requiresQr;
  final preparedIds = <String>[];
  final recordedIds = <String>[];
  final recoveredIds = <String>[];
  PunchAction? lastAction;

  @override
  Future<PreparePunchResult> prepare({
    required String requestId,
    required String employeeCode,
    required String pin,
    required PunchAction action,
    String? branchToken,
  }) async {
    preparedIds.add(requestId);
    lastAction = action;
    final failure = prepareFailure;
    if (failure != null) {
      throw failure;
    }
    return PreparePunchResult(
      requestId: requestId,
      challenge: 'challenge-$requestId',
      requiresQr: requiresQr,
      requiresLocation: requiresLocation,
    );
  }

  @override
  Future<PunchReceipt> record({
    required String requestId,
    required String challenge,
    String? branchToken,
    LocationReading? location,
  }) async {
    recordedIds.add(requestId);
    final failure = recordFailure;
    if (failure != null) {
      throw failure;
    }
    return PunchReceipt(
      requestId: requestId,
      punchId: 'punch-1',
      action: lastAction ?? PunchAction.inn,
      occurredAt: DateTime.utc(2026, 3, 2, 7, 5),
      employeeCode: '000001',
      branchName: 'HQ',
    );
  }

  @override
  Future<PunchReceipt?> recover({
    required String requestId,
    required String employeeCode,
    required String pin,
    required PunchAction action,
  }) async {
    recoveredIds.add(requestId);
    return recoverReceipt;
  }
}

class ScriptedLocationGateway implements LocationGateway {
  ScriptedLocationGateway({this.allowed = true, this.reading, this.failure});

  bool allowed;
  LocationReading? reading;
  AppFailure? failure;

  @override
  Future<bool> ensurePermission() async {
    if (!allowed) {
      return false;
    }
    return true;
  }

  @override
  Future<LocationReading> readOnce() async {
    final error = failure;
    if (error != null) {
      throw error;
    }
    return reading ??
        LocationReading(
          lat: 30.0444,
          lng: 31.2357,
          accuracyM: 8,
          measuredAt: DateTime.utc(2026, 3, 2, 7, 5),
        );
  }
}
