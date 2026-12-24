import 'dart:convert';

import '../../../core/network/app_failure.dart';

class PunchMappedError {
  const PunchMappedError({
    required this.code,
    required this.message,
    this.distanceM,
  });

  final String code;
  final String message;
  final double? distanceM;
}

class PunchErrorMapper {
  static PunchMappedError fromFunctionFailure({
    required int status,
    required Object? details,
  }) {
    final map = _asMap(details);
    final code = (map['error'] ?? map['reason'] ?? 'verification_failed')
        .toString();
    final distance = map['distance_m'];
    return PunchMappedError(
      code: code,
      message: code,
      distanceM: distance is num
          ? distance.toDouble()
          : double.tryParse('$distance'),
    );
  }

  static AppFailure toFailure(PunchMappedError mapped) {
    return AppFailure(
      FailureKind.validation,
      mapped.message,
      code: mapped.code,
      distanceM: mapped.distanceM,
    );
  }

  static Map<String, dynamic> _asMap(Object? details) {
    if (details is Map<String, dynamic>) {
      return details;
    }
    if (details is Map) {
      return details.map((key, value) => MapEntry(key.toString(), value));
    }
    if (details is String && details.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(details);
        return _asMap(decoded);
      } catch (_) {
        return {'error': 'verification_failed'};
      }
    }
    return {'error': 'verification_failed'};
  }
}
