import 'dart:convert';
import 'dart:io';

import 'package:dawam/core/config/app_config.dart';
import 'package:dawam/core/network/supabase_gateway.dart';
import 'package:dawam/features/attendance/data/supabase_punch_repository.dart';
import 'package:dawam/features/attendance/presentation/bloc/punch_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../acceptance/live_support.dart';
import 'scripted_punch.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});

  testWidgets(
    'quota 429 through the real Dawam client and BLoC never looks accepted',
    timeout: const Timeout(Duration(seconds: 30)),
    (tester) async {
      var recordCalls = 0;
      var prepareCalls = 0;
      var allowRecord = false;

      await tester.runAsync(() async {
        HttpOverrides.global = AllowRealHttp();
        mockLivePlugins();
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        server.listen((request) async {
          await utf8.decoder.bind(request).join();
          final path = request.uri.path;
          request.response.headers.contentType = ContentType.json;
          if (path.endsWith('/prepare-punch')) {
            prepareCalls += 1;
            request.response.statusCode = 200;
            request.response.write(
              jsonEncode({
                'ok': true,
                'challenge': 'challenge-quota',
                'requires_qr': false,
                'requires_location': false,
              }),
            );
          } else if (path.endsWith('/record-punch')) {
            recordCalls += 1;
            if (!allowRecord) {
              request.response.statusCode = 429;
              request.response.headers.set('retry-after', '1');
              request.response.write(
                jsonEncode({
                  'message': 'Too Many Requests',
                  'error': 'quota_exceeded',
                }),
              );
            } else {
              request.response.statusCode = 200;
              request.response.write(
                jsonEncode({
                  'ok': true,
                  'accepted': true,
                  'punch_id': 'punch-quota',
                  'request_id': 'req-quota',
                  'action': 'IN',
                  'occurred_at': '2026-03-02T07:05:00Z',
                  'employee_code': '000001',
                  'branch_name': 'HQ',
                }),
              );
            }
          } else {
            request.response.statusCode = 200;
            request.response.write('{}');
          }
          await request.response.close();
        });

        final gateway = SupabaseGateway(
          AppConfig(
            supabaseUrl: 'http://127.0.0.1:${server.port}',
            supabaseAnonKey: 'quota-anon-key',
          ),
        );
        await gateway.initialize();
        expect(gateway.isReady, isTrue);

        final bloc = PunchBloc(
          repository: SupabasePunchRepository(gateway),
          locationGateway: ScriptedLocationGateway(),
        );
        final started = bloc.stream.firstWhere(
          (state) => state.requestId != null,
        );
        bloc.add(PunchStarted());
        await started.timeout(const Duration(seconds: 5));

        final rejectedFuture = bloc.stream.firstWhere(
          (state) =>
              !state.busy &&
              state.phase != PunchPhase.preparing &&
              state.phase != PunchPhase.editing &&
              state.phase != PunchPhase.verifying,
        );
        bloc.add(PunchSubmitted(employeeCode: '000001', pin: '000000'));
        final rejected = await rejectedFuture.timeout(
          const Duration(seconds: 8),
        );

        expect(prepareCalls, 1);
        expect(recordCalls, 1);
        expect(rejected.receipt, isNull);
        expect(rejected.phase, isNot(PunchPhase.receipt));
        expect(rejected.phase, PunchPhase.error);
        expect(rejected.message, 'quota_exceeded');

        await Future<void>.delayed(const Duration(seconds: 1));
        allowRecord = true;
        final acceptedFuture = bloc.stream.firstWhere(
          (state) => !state.busy && state.receipt != null,
        );
        bloc.add(PunchSubmitted(employeeCode: '000001', pin: '000000'));
        final accepted = await acceptedFuture.timeout(
          const Duration(seconds: 8),
        );
        expect(prepareCalls, 2);
        expect(accepted.phase, PunchPhase.receipt);
        expect(accepted.receipt?.punchId, 'punch-quota');

        await bloc.close();
        await server.close(force: true);
      });
    },
  );
}
