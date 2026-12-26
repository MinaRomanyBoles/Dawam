import 'package:dawam/core/network/fail_closed.dart';
import 'package:dawam/features/attendance/data/punch_transport.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('fetch failures after a possible send are uncertain', () {
    const error = FunctionsFetchException(
      details: 'Connection closed before full header was received',
    );
    expect(PunchTransport.isUncertain(error), isTrue);
    expect(isUncertainTransport(error), isTrue);
  });

  test('structured location_outside remains a definitive rejection', () {
    const error = FunctionsHttpException(
      status: 400,
      details: {'ok': false, 'error': 'location_outside', 'distance_m': 50.01},
    );
    expect(PunchTransport.isUncertain(error), isFalse);
    expect(PunchTransport.isStructuredPunchBody(error.details), isTrue);
  });

  test('explicit unknown_outcome JSON stays uncertain', () {
    const error = FunctionsHttpException(
      status: 503,
      details: {
        'ok': false,
        'unknown': true,
        'error': 'unknown_outcome',
        'request_id': 'req-1',
      },
    );
    expect(PunchTransport.isUncertain(error), isTrue);
    expect(PunchTransport.isStructuredPunchBody(error.details), isFalse);
  });

  test('unstructured dropped function bodies are uncertain', () {
    const error = FunctionException(
      status: 400,
      details: 'Connection closed before full header was received',
    );
    expect(PunchTransport.isUncertain(error), isTrue);
  });

  test('provider quota exhaustion is not treated as an accepted punch', () {
    const error = FunctionsHttpException(
      status: 429,
      details: {'message': 'Too Many Requests', 'error': 'quota_exceeded'},
    );
    expect(PunchTransport.isStructuredPunchBody(error.details), isTrue);
    expect(PunchTransport.isUnknownOutcomeBody(error.details), isFalse);
    expect(error.details['accepted'], isNot(true));
  });
}
