import 'dart:async';

import 'package:dawam/core/config/app_config.dart';
import 'package:dawam/core/network/app_failure.dart';
import 'package:dawam/core/network/fail_closed.dart';
import 'package:dawam/core/network/supabase_gateway.dart';
import 'package:flutter_test/flutter_test.dart';

class _ReadyGateway extends SupabaseGateway {
  _ReadyGateway()
    : super(
        const AppConfig(
          supabaseUrl: 'http://127.0.0.1:54321',
          supabaseAnonKey: 'test-anon',
        ),
      );

  @override
  bool get isReady => true;
}

class _Probe with FailClosed {
  _Probe(this.gateway);

  @override
  final SupabaseGateway gateway;
}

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

  test('hung RPC times out as an unknown outcome', () async {
    final previous = failClosedRequestTimeout;
    failClosedRequestTimeout = const Duration(milliseconds: 20);
    addTearDown(() => failClosedRequestTimeout = previous);
    final probe = _Probe(_ReadyGateway());
    await expectLater(
      probe.closedAsync(() => Completer<void>().future),
      throwsA(
        isA<AppFailure>().having(
          (error) => error.isUnknownOutcome,
          'unknownOutcome',
          isTrue,
        ),
      ),
    );
  });
}
