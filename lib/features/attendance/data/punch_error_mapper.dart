import 'dart:convert';

import '../../../core/network/app_failure.dart';

class PunchMappedError {
  const PunchMappedError({
    required this.code,
    required this.message,
    this.distanceM,
    this.allowedRadiusM,
    this.retryAfterSeconds,
  });

  final String code;
  final String message;
  final double? distanceM;
  final int? allowedRadiusM;
  final int? retryAfterSeconds;
}

class PunchErrorMapper {
  static int? parsePositiveRadius(Object? raw) {
    int? parsed;
    if (raw is int) {
      parsed = raw;
    } else if (raw is num && raw == raw.truncateToDouble()) {
      parsed = raw.toInt();
    } else if (raw is String) {
      parsed = int.tryParse(raw.trim());
    }
    if (parsed == null || parsed <= 0) {
      return null;
    }
    return parsed;
  }

  static PunchMappedError fromFunctionFailure({
    required int status,
    required Object? details,
  }) {
    final map = _asMap(details);
    final code = (map['error'] ?? map['reason'] ?? 'verification_failed')
        .toString();
    final distance = map['distance_m'];
    final allowedRadius = parsePositiveRadius(
      map['allowed_radius_m'] ?? map['verification_radius_m'],
    );
    return PunchMappedError(
      code: code,
      message: code,
      distanceM: distance is num
          ? distance.toDouble()
          : double.tryParse('$distance'),
      allowedRadiusM: allowedRadius,
      retryAfterSeconds:
          map['retry_after_s'] as int? ?? map['retry_after_seconds'] as int?,
    );
  }

  static AppFailure toFailure(PunchMappedError mapped) {
    return AppFailure(
      FailureKind.validation,
      mapped.message,
      code: mapped.code,
      distanceM: mapped.distanceM,
      allowedRadiusM: mapped.allowedRadiusM,
      retryAfterSeconds: mapped.retryAfterSeconds,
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
