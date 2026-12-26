enum PunchAction { inn, out }

extension PunchActionWire on PunchAction {
  String get wire => this == PunchAction.inn ? 'IN' : 'OUT';

  static PunchAction parse(String? value) {
    return value?.toUpperCase() == 'OUT' ? PunchAction.out : PunchAction.inn;
  }
}

class LocationReading {
  const LocationReading({
    required this.lat,
    required this.lng,
    required this.accuracyM,
    required this.measuredAt,
  });

  final double lat;
  final double lng;
  final double accuracyM;
  final DateTime measuredAt;
}

class PreparePunchResult {
  const PreparePunchResult({
    required this.requestId,
    this.challenge,
    this.requiresQr = false,
    this.requiresLocation = false,
    this.allowedRadiusM,
    this.existingReceipt,
    this.retryAfterSeconds,
  });

  final String requestId;
  final String? challenge;
  final bool requiresQr;
  final bool requiresLocation;
  final int? allowedRadiusM;
  final PunchReceipt? existingReceipt;
  final int? retryAfterSeconds;
}

class PunchReceipt {
  const PunchReceipt({
    required this.requestId,
    required this.punchId,
    required this.action,
    required this.occurredAt,
    required this.employeeCode,
    this.branchName,
  });

  final String requestId;
  final String punchId;
  final PunchAction action;
  final DateTime occurredAt;
  final String employeeCode;
  final String? branchName;
}

class PunchAttemptDraft {
  PunchAttemptDraft({
    required this.requestId,
    required this.employeeCode,
    required this.action,
    this.pin = '',
  });

  final String requestId;
  String employeeCode;
  String pin;
  PunchAction action;
  String? branchToken;
  String? challenge;
  LocationReading? location;
  bool requiresQr = false;
  bool requiresLocation = false;

  void clearSecrets() {
    pin = '';
    challenge = null;
    location = null;
  }
}
