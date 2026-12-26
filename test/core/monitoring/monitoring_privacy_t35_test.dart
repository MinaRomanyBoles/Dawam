import 'dart:io';

import 'package:dawam/core/network/app_failure.dart';
import 'package:dawam/core/network/fail_closed.dart';
import 'package:dawam/core/network/supabase_gateway.dart';
import 'package:dawam/core/config/app_config.dart';
import 'package:flutter_test/flutter_test.dart';

class _ReadyGateway extends SupabaseGateway {
  _ReadyGateway()
    : super(
        const AppConfig(
          supabaseUrl: 'https://example.invalid',
          supabaseAnonKey: 'anon-key',
        ),
      );

  @override
  bool get isReady => true;
}

class _FailClosedProbe with FailClosed {
  @override
  final SupabaseGateway gateway = _ReadyGateway();

  Future<T> run<T>(Future<T> Function() fn) => closedAsync(fn);
}

void main() {
  test(
    'T35/Q47: lib/ contains no raw print/debugPrint calls that could leak PII or coordinates',
    () {
      final libDir = Directory('lib');
      final offenders = <String>[];
      for (final entity in libDir.listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final content = entity.readAsStringSync();
        if (RegExp(r'\b(debugPrint|print)\s*\(').hasMatch(content)) {
          offenders.add(entity.path);
        }
      }
      expect(offenders, isEmpty);
    },
  );

  test(
    'T35/Q47: transport failures redact raw socket messages into error code only',
    () async {
      final probe = _FailClosedProbe();
      await expectLater(
        () => probe.run<void>(() async {
          throw Exception(
            'SocketException: Connection reset for owner@example.test pin=482913 lat=30.0444',
          );
        }),
        throwsA(
          isA<AppFailure>()
              .having((f) => f.kind, 'kind', FailureKind.unknownOutcome)
              .having((f) => f.code, 'code', 'unknown_outcome')
              .having(
                (f) => f.message.contains('owner@example.test'),
                'no email',
                isFalse,
              )
              .having((f) => f.message.contains('482913'), 'no pin', isFalse)
              .having(
                (f) => f.message.contains('30.0444'),
                'no coordinates',
                isFalse,
              ),
        ),
      );
    },
  );
}
