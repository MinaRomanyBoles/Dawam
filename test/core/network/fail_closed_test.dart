import 'package:dawam/core/network/fail_closed.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('connection closed is treated as an uncertain transport outcome', () {
    expect(
      isUncertainTransport(
        Exception('Connection closed before full header was received'),
      ),
      isTrue,
    );
  });

  test('validation text is not treated as a transport drop', () {
    expect(isUncertainTransport(Exception('verification_failed')), isFalse);
  });
}
