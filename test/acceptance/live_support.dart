import 'dart:convert';
import 'dart:io';

import 'package:dawam/app/company_flow_coordinator.dart';
import 'package:dawam/app/di.dart';
import 'package:dawam/core/config/app_config.dart';
import 'package:dawam/core/network/supabase_gateway.dart';
import 'package:dawam/features/activity_log/data/supabase_audit_repository.dart';
import 'package:dawam/features/attendance/data/supabase_punch_repository.dart';
import 'package:dawam/features/attendance/domain/location_gateway.dart';
import 'package:dawam/features/attendance/domain/punch_models.dart';
import 'package:dawam/features/auth/data/supabase_auth_repository.dart';
import 'package:dawam/features/auth/domain/session_models.dart';
import 'package:dawam/features/reviews/data/supabase_review_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../support/fakes.dart';

class LiveIds {
  LiveIds(this.map);
  final Map<String, dynamic> map;

  String operator [](String key) => map[key].toString();
}

class AllowRealHttp extends HttpOverrides {}

class CountingLocationGateway implements LocationGateway {
  CountingLocationGateway(this.reading, {this.failIfCalled = false});

  final LocationReading reading;
  final bool failIfCalled;
  int reads = 0;
  int permissionChecks = 0;

  @override
  Future<bool> ensurePermission() async {
    permissionChecks += 1;
    if (failIfCalled) {
      fail('location capture ran while checking was disabled');
    }
    return true;
  }

  @override
  Future<LocationReading> readOnce() async {
    reads += 1;
    if (failIfCalled) {
      fail('location capture ran while checking was disabled');
    }
    return reading;
  }
}

LocationReading outsideReading() {
  return LocationReading(
    lat: 30.0448498,
    lng: 31.2357,
    accuracyM: 8,
    measuredAt: DateTime.now().toUtc(),
  );
}

LocationReading insideReading() {
  return LocationReading(
    lat: 30.0444,
    lng: 31.2357,
    accuracyM: 8,
    measuredAt: DateTime.now().toUtc(),
  );
}

bool liveConfigured() {
  final config = AppConfig.fromEnvironment();
  final ids = File('test/acceptance/live_ids.json');
  return config.isConfigured &&
      config.supabaseUrl.contains('127.0.0.1') &&
      ids.existsSync();
}

LiveIds loadLiveIds() {
  final raw = File('test/acceptance/live_ids.json').readAsStringSync();
  return LiveIds(jsonDecode(raw) as Map<String, dynamic>);
}

String liveSecret(String name) {
  final value = Platform.environment[name];
  if (value == null || value.isEmpty) {
    fail('missing acceptance secret $name');
  }
  return value;
}

TestSupabaseGateway? _sharedLiveGateway;

class TestSupabaseGateway extends SupabaseGateway {
  TestSupabaseGateway(super.config);
  bool _ready = false;

  @override
  bool get isReady => _ready && config.isConfigured;

  @override
  Future<void> initialize() async {
    await super.initialize();
    if (super.isReady) {
      _ready = true;
      return;
    }
    try {
      Supabase.instance.client;
      _ready = true;
    } catch (_) {
      _ready = false;
    }
  }

  @override
  SupabaseClient requireClient() {
    if (!isReady) {
      throw StateError('gateway not ready');
    }
    return Supabase.instance.client;
  }
}

void mockLivePlugins() {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockStreamHandler(
        const EventChannel('com.llfbandit.app_links/events'),
        MockStreamHandler.inline(onListen: (arguments, events) {}),
      );
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
        const MethodChannel('com.llfbandit.app_links/messages'),
        (call) async => null,
      );
}

Future<AppDependencies> liveDependencies({
  required LocationGateway locationGateway,
  String? supabaseUrl,
  FakeConnectivity? connectivity,
}) async {
  HttpOverrides.global = AllowRealHttp();
  mockLivePlugins();
  SharedPreferences.setMockInitialValues({});
  final env = AppConfig.fromEnvironment();
  final config = AppConfig(
    supabaseUrl: supabaseUrl ?? env.supabaseUrl,
    supabaseAnonKey: env.supabaseAnonKey,
  );
  if (!config.supabaseUrl.contains('127.0.0.1')) {
    fail('refusing non-local backend');
  }
  final gateway = _sharedLiveGateway ??= TestSupabaseGateway(config);
  await gateway.initialize();
  if (!gateway.isReady) {
    fail('local supabase gateway failed to initialize');
  }
  return AppDependencies(
    config: config,
    gateway: gateway,
    connectivity: connectivity ?? FakeConnectivity(),
    authRepository: SupabaseAuthRepository(gateway),
    biometricGateway: FakeBiometricGateway(),
    organizationRepository: EmptyOrgRepository(),
    employeeRepository: EmptyEmployeeRepository(),
    scheduleRepository: EmptyScheduleRepository(),
    sessionRepository: EmptySessionRepository(),
    punchRepository: SupabasePunchRepository(gateway),
    locationGateway: locationGateway,
    dashboardRepository: EmptyDashboardRepository(),
    alertsRepository: EmptyAlertsRepository(),
    auditRepository: SupabaseAuditRepository(gateway),
    reviewRepository: SupabaseReviewRepository(gateway),
    reportRepository: EmptyReportRepository(),
    periodRepository: EmptyPeriodRepository(),
    preferencesRepository: FakePreferencesRepository(),
    companyFlowCoordinator: CompanyFlowCoordinator(),
  );
}

Future<void> signInManager(AppDependencies deps) async {
  final identity = await deps.authRepository.signIn(
    email: liveSecret('ACC_MANAGER_EMAIL'),
    password: liveSecret('ACC_MANAGER_PASSWORD'),
  );
  expect(identity.emailConfirmed, isTrue);
}

Future<String> psql(String sql) async {
  final proc = await Process.start('wsl', [
    'docker',
    'exec',
    '-i',
    'supabase_db_dawam_app',
    'psql',
    '-U',
    'postgres',
    '-d',
    'postgres',
    '-t',
    '-A',
    '-v',
    'ON_ERROR_STOP=1',
  ]);
  proc.stdin.write(sql);
  await proc.stdin.close();
  final out = await utf8.decodeStream(proc.stdout);
  final err = await utf8.decodeStream(proc.stderr);
  final code = await proc.exitCode;
  if (code != 0) {
    fail('privileged helper failed: $err');
  }
  return out.trim();
}

Future<T> runLive<T>(WidgetTester tester, Future<T> Function() body) async {
  final result = await tester.runAsync(() {
    return body().timeout(
      const Duration(seconds: 60),
      onTimeout: () {
        fail('live async callback timed out');
      },
    );
  });
  if (result == null && null is! T) {
    fail('live async callback returned null');
  }
  return result as T;
}

Future<void> finishLiveWidgetTest(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 16));
}

Future<void> pumpUntil(
  WidgetTester tester,
  bool Function() done, {
  int maxPumps = 80,
  Duration limit = const Duration(seconds: 20),
}) async {
  final deadline = DateTime.now().add(limit);
  for (var i = 0; i < maxPumps && DateTime.now().isBefore(deadline); i++) {
    final remaining = deadline.difference(DateTime.now());
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)))
        .timeout(
          remaining.isNegative ? Duration.zero : remaining,
          onTimeout: () {
            fail('live pump wait timed out');
          },
        );
    await tester.pump(const Duration(milliseconds: 50));
    if (done()) {
      return;
    }
  }
  fail('timed out waiting for UI condition');
}

ManagerIdentity fakeManager() {
  return const ManagerIdentity(
    userId: 'live-manager',
    email: 'acc-manager@example.test',
    emailConfirmed: true,
  );
}
