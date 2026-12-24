import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/network/fail_closed.dart';

class PunchTransport {
  static bool isUncertain(Object error) {
    if (error is FunctionsFetchException ||
        (error is FunctionException && error.status == 0)) {
      return true;
    }
    if (error is FunctionException) {
      if (isUnknownOutcomeBody(error.details)) {
        return true;
      }
      if (isStructuredPunchBody(error.details)) {
        return false;
      }
      if (error.status >= 500 || error.status == 0) {
        return true;
      }
      return isUncertainTransport(error) || error.details != null;
    }
    return isUncertainTransport(error);
  }

  static bool isStructuredPunchBody(Object? details) {
    final map = asMap(details);
    if (map == null) {
      return false;
    }
    if (map['unknown'] == true || map['error'] == 'unknown_outcome') {
      return false;
    }
    return map.containsKey('error') ||
        map.containsKey('ok') ||
        map.containsKey('accepted') ||
        map.containsKey('challenge') ||
        map.containsKey('reason');
  }

  static bool isUnknownOutcomeBody(Object? details) {
    final map = asMap(details);
    if (map == null) {
      return false;
    }
    return map['unknown'] == true || map['error'] == 'unknown_outcome';
  }

  static Map<String, dynamic>? asMap(Object? details) {
    if (details is Map<String, dynamic>) {
      return details;
    }
    if (details is Map) {
      return details.map((key, value) => MapEntry(key.toString(), value));
    }
    if (details is String && details.trim().isNotEmpty) {
      try {
        return asMap(jsonDecode(details));
      } catch (_) {
        return null;
      }
    }
    return null;
  }
}
