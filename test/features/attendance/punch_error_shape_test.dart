import 'package:dawam/features/attendance/data/punch_error_mapper.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'HTTP 400 JSON body with location_outside is a structured rejection',
    () {
      final mapped = PunchErrorMapper.fromFunctionFailure(
        status: 400,
        details: {
          'ok': false,
          'error': 'location_outside',
          'distance_m': 50.01,
        },
      );
      expect(mapped.code, 'location_outside');
      expect(mapped.distanceM, closeTo(50.01, 0.0001));
      expect(mapped.message.contains('30.'), isFalse);
      expect(mapped.message.contains('31.'), isFalse);
    },
  );

  test('string JSON details from a non-success Edge response still parse', () {
    final mapped = PunchErrorMapper.fromFunctionFailure(
      status: 400,
      details: '{"ok":false,"error":"location_outside","distance_m":72.4}',
    );
    expect(mapped.code, 'location_outside');
    expect(mapped.distanceM, closeTo(72.4, 0.0001));
  });
}
