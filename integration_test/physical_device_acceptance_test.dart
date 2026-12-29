import 'dart:async';

import 'package:dawam/app/di.dart';
import 'package:dawam/core/config/app_config.dart';
import 'package:dawam/core/network/app_failure.dart';
import 'package:dawam/core/network/connectivity_monitor.dart';
import 'package:dawam/core/network/supabase_gateway.dart';
import 'package:dawam/features/attendance/data/supabase_punch_repository.dart';
import 'package:dawam/features/attendance/domain/location_gateway.dart';
import 'package:dawam/features/attendance/domain/punch_models.dart';
import 'package:dawam/features/attendance/presentation/bloc/punch_bloc.dart';
import 'package:dawam/features/auth/domain/biometric_gateway.dart';
import 'package:dawam/features/auth/domain/session_models.dart';
import 'package:dawam/features/auth/presentation/bloc/session_bloc.dart';
import 'package:dawam/features/organizations/data/supabase_organization_repository.dart';
import 'package:dawam/features/reviews/data/supabase_review_repository.dart';
import 'package:dawam/features/sessions/data/supabase_branch_session_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

class _AlwaysOnline implements ConnectivityMonitor {
  @override
  Future<bool> isOnline() async => true;

  @override
  Stream<bool> get online => const Stream.empty();
}

class _DeterministicLocation implements LocationGateway {
  _DeterministicLocation(this.reading);

  LocationReading reading;
  int reads = 0;

  @override
  Future<bool> ensurePermission() async => true;

  @override
  Future<LocationReading> readOnce() async {
    reads += 1;
    return reading;
  }
}

class _StubBiometric implements BiometricGateway {
  @override
  Future<bool> canCheck() async => true;

  @override
  Future<bool> authenticate({required String reason}) async => true;
}

class _ClientGateway extends SupabaseGateway {
  _ClientGateway(super.config, this._client);
  final SupabaseClient _client;

  @override
  bool get isReady => true;

  @override
  Future<void> initialize() async {}

  @override
  SupabaseClient requireClient() => _client;
}

Future<PunchState> _waitForPhase(
  PunchBloc bloc,
  Set<PunchPhase> targets, {
  Duration timeout = const Duration(seconds: 20),
}) async {
  if (targets.contains(bloc.state.phase)) return bloc.state;
  return bloc.stream
      .firstWhere((s) => targets.contains(s.phase))
      .timeout(timeout);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const email = String.fromEnvironment('DAWAM_ACC_EMAIL');
  const password = String.fromEnvironment('DAWAM_ACC_PASSWORD');
  const pin = String.fromEnvironment('DAWAM_ACC_PIN');
  const companyId = String.fromEnvironment('DAWAM_ACC_COMPANY_ID');
  const branch25Id = String.fromEnvironment('DAWAM_ACC_BRANCH25_ID');
  const branch100Id = String.fromEnvironment('DAWAM_ACC_BRANCH100_ID');
  const emp25InCode = String.fromEnvironment('DAWAM_ACC_EMP25_IN');
  const emp25OutCode = String.fromEnvironment('DAWAM_ACC_EMP25_OUT');
  const emp100InCode = String.fromEnvironment('DAWAM_ACC_EMP100_IN');
  const emp100OutCode = String.fromEnvironment('DAWAM_ACC_EMP100_OUT');
  const empRaceCode = String.fromEnvironment('DAWAM_ACC_EMP_RACE');
  const empGpsOffCode = String.fromEnvironment('DAWAM_ACC_EMP_GPSOFF');
  const reviewId = String.fromEnvironment('DAWAM_ACC_REVIEW_ID');

  final configured =
      email.isNotEmpty &&
      password.isNotEmpty &&
      companyId.isNotEmpty &&
      branch25Id.isNotEmpty &&
      branch100Id.isNotEmpty;

  test('real-device acceptance: 033 radius & locks, T09, T12, T13/T14, Q16', () async {
    if (!configured) {
      markTestSkipped(
        'Device acceptance fixture is incomplete; T09/T12/T13/T14/Q16 were not executed',
      );
      return;
    }

    final config = AppConfig.fromEnvironment();
    expect(
      config.supabaseUrl.contains('127.0.0.1'),
      isTrue,
      reason: 'Pre-merge real-device test must target isolated local backend',
    );

    final deps = AppDependencies.production(config: config);
    await deps.gateway.initialize();

    // Secondary independent HTTP SupabaseClient for genuine two-client races (T12, 033 conflict)
    final secondClient = SupabaseClient(
      config.supabaseUrl,
      config.supabaseAnonKey,
    );
    final secondGateway = _ClientGateway(config, secondClient);

    try {
      // 1. Manager sign-in on BOTH independent clients
      await deps.authRepository.signIn(email: email, password: password);
      await secondClient.auth.signInWithPassword(
        email: email,
        password: password,
      );

      final orgRepo1 = SupabaseOrganizationRepository(deps.gateway);
      final orgRepo2 = SupabaseOrganizationRepository(secondGateway);
      final sessionRepo = SupabaseBranchSessionRepository(deps.gateway);
      final punchRepo1 = SupabasePunchRepository(deps.gateway);
      final punchRepo2 = SupabasePunchRepository(secondGateway);

      // 2. Branch custom radius persistence, cold-reload refetch, 033 version_required & version_conflict
      final initialBranches = await orgRepo1.listBranches(companyId);
      final b25Initial = initialBranches.firstWhere((b) => b.id == branch25Id);
      expect(b25Initial.verificationRadiusM, 25);

      // Update 25 -> 120 with current version
      final updated120 = await orgRepo1.saveBranch(
        companyId: companyId,
        branchId: branch25Id,
        name: b25Initial.name,
        latitude: 30.0444,
        longitude: 31.2357,
        verificationRadiusM: 120,
        expectedVersion: b25Initial.version,
      );
      expect(updated120.verificationRadiusM, 120);
      expect(updated120.version, b25Initial.version + 1);

      // Cold refetch via fresh repository instance
      final coldBranches = await SupabaseOrganizationRepository(
        deps.gateway,
      ).listBranches(companyId);
      expect(
        coldBranches.firstWhere((b) => b.id == branch25Id).verificationRadiusM,
        120,
      );

      // 033 client + server version_required guard (NULL expectedVersion must NEVER overwrite custom 120m with 50m)
      await expectLater(
        () => orgRepo1.saveBranch(
          companyId: companyId,
          branchId: branch25Id,
          name: b25Initial.name,
          latitude: 30.0444,
          longitude: 31.2357,
          verificationRadiusM: 50,
          expectedVersion: null,
        ),
        throwsA(
          isA<AppFailure>().having((f) => f.code, 'code', 'version_required'),
        ),
      );
      await expectLater(
        () => deps.gateway.requireClient().rpc(
          'manage_organization',
          params: {
            'p_company_id': companyId,
            'p_level': 'branch',
            'p_payload': {
              'id': branch25Id,
              'name': b25Initial.name,
              'verification_radius_m': 50,
            },
          },
        ),
        throwsA(
          predicate<Object>((e) => e.toString().contains('version_required')),
        ),
      );

      // Second independent client updates branch back to 25m -> bumps version
      final updatedBack25 = await orgRepo2.saveBranch(
        companyId: companyId,
        branchId: branch25Id,
        name: b25Initial.name,
        latitude: 30.0444,
        longitude: 31.2357,
        verificationRadiusM: 25,
        expectedVersion: updated120.version,
      );
      expect(updatedBack25.verificationRadiusM, 25);

      // First client submits stale version -> must fail with version_conflict
      await expectLater(
        () => orgRepo1.saveBranch(
          companyId: companyId,
          branchId: branch25Id,
          name: b25Initial.name,
          latitude: 30.0444,
          longitude: 31.2357,
          verificationRadiusM: 88,
          expectedVersion: updated120.version,
        ),
        throwsA(
          isA<AppFailure>().having((f) => f.kind, 'kind', FailureKind.conflict),
        ),
      );

      // 3. T09: Session start, QR rotation invalidating old token, wrong-branch rejection
      await sessionRepo.control(
        companyId: companyId,
        branchId: branch25Id,
        action: 'start',
        continuous: true,
        requiresQr: true,
        requiresLocation: true,
      );
      await sessionRepo.control(
        companyId: companyId,
        branchId: branch100Id,
        action: 'start',
        continuous: true,
        requiresQr: false,
        requiresLocation: true,
      );

      final oldLink25 = await sessionRepo.issueQr(companyId, branch25Id);
      final currentLink25 = await sessionRepo.rotateQr(companyId, branch25Id);
      expect(currentLink25, isNot(equals(oldLink25)));
      final oldToken25 = await sessionRepo.resolveBranchLink(
        Uri.parse(oldLink25),
      );
      final currentToken25 = await sessionRepo.resolveBranchLink(
        Uri.parse(currentLink25),
      );
      expect(oldToken25, isNotNull);
      expect(currentToken25, isNotNull);

      final wrongBranchLink = await sessionRepo.issueQr(companyId, branch100Id);
      final wrongBranchToken = await sessionRepo.resolveBranchLink(
        Uri.parse(wrongBranchLink),
      );

      // Stale rotated-out token T1 rejected
      await expectLater(
        () => punchRepo1.prepare(
          requestId: const Uuid().v4(),
          employeeCode: emp25InCode,
          pin: pin,
          action: PunchAction.inn,
          branchToken: oldToken25,
        ),
        throwsA(isA<AppFailure>()),
      );

      // Wrong-branch token rejected
      await expectLater(
        () => punchRepo1.prepare(
          requestId: const Uuid().v4(),
          employeeCode: emp25InCode,
          pin: pin,
          action: PunchAction.inn,
          branchToken: wrongBranchToken,
        ),
        throwsA(isA<AppFailure>()),
      );

      // 4. T13 & T14: ~40m reading FAILS on 25m branch (IN + OUT, S03 allowedRadiusM=25)
      //    and SUCCEEDS on 100m branch (IN + OUT, receipt preserves branchName)
      final reading40m = LocationReading(
        lat: 30.04476,
        lng: 31.2357,
        accuracyM: 5,
        measuredAt: DateTime.now().toUtc(),
      );

      // 4a. 25m branch IN -> S03 outside with allowedRadiusM == 25 (NOT 50)
      final loc25In = _DeterministicLocation(reading40m);
      final bloc25In = PunchBloc(
        repository: punchRepo1,
        locationGateway: loc25In,
        connectivity: _AlwaysOnline(),
      );
      bloc25In.add(
        PunchStarted(action: PunchAction.inn, branchToken: currentToken25),
      );
      bloc25In.add(PunchSubmitted(employeeCode: emp25InCode, pin: pin));
      final p25In = await _waitForPhase(bloc25In, {
        PunchPhase.needLocation,
        PunchPhase.needQr,
        PunchPhase.error,
      });
      expect(
        p25In.phase,
        PunchPhase.needLocation,
        reason: '4a prepare got ${p25In.phase}: ${p25In.message}',
      );
      expect(p25In.allowedRadiusM, 25);
      bloc25In.add(PunchLocationConfirmed());
      final s25In = await _waitForPhase(bloc25In, {
        PunchPhase.outside,
        PunchPhase.receipt,
        PunchPhase.error,
      });
      expect(
        s25In.phase,
        PunchPhase.outside,
        reason: '4a record got ${s25In.phase}: ${s25In.message}',
      );
      expect(s25In.allowedRadiusM, 25);
      expect((s25In.distanceM ?? 0) > 25, isTrue);
      await bloc25In.close();

      // 4b. 25m branch OUT -> S03 outside with allowedRadiusM == 25
      final loc25Out = _DeterministicLocation(reading40m);
      final bloc25Out = PunchBloc(
        repository: punchRepo1,
        locationGateway: loc25Out,
        connectivity: _AlwaysOnline(),
      );
      bloc25Out.add(
        PunchStarted(action: PunchAction.out, branchToken: currentToken25),
      );
      bloc25Out.add(PunchSubmitted(employeeCode: emp25OutCode, pin: pin));
      final p25Out = await _waitForPhase(bloc25Out, {
        PunchPhase.needLocation,
        PunchPhase.needQr,
        PunchPhase.error,
      });
      expect(
        p25Out.phase,
        PunchPhase.needLocation,
        reason: '4b prepare got ${p25Out.phase}: ${p25Out.message}',
      );
      bloc25Out.add(PunchLocationConfirmed());
      final s25Out = await _waitForPhase(bloc25Out, {
        PunchPhase.outside,
        PunchPhase.receipt,
        PunchPhase.error,
      });
      expect(
        s25Out.phase,
        PunchPhase.outside,
        reason: '4b record got ${s25Out.phase}: ${s25Out.message}',
      );
      expect(s25Out.allowedRadiusM, 25);
      await bloc25Out.close();

      // 4c. 100m branch IN with exact same 40m reading -> ACCEPTED + branch_name preserved
      final loc100In = _DeterministicLocation(reading40m);
      final bloc100In = PunchBloc(
        repository: punchRepo1,
        locationGateway: loc100In,
        connectivity: _AlwaysOnline(),
      );
      bloc100In.add(PunchStarted(action: PunchAction.inn));
      bloc100In.add(PunchSubmitted(employeeCode: emp100InCode, pin: pin));
      final p100In = await _waitForPhase(bloc100In, {
        PunchPhase.needLocation,
        PunchPhase.error,
      });
      expect(
        p100In.phase,
        PunchPhase.needLocation,
        reason: '4c prepare got ${p100In.phase}: ${p100In.message}',
      );
      expect(p100In.allowedRadiusM, 100);
      bloc100In.add(PunchLocationConfirmed());
      final s100In = await _waitForPhase(bloc100In, {
        PunchPhase.receipt,
        PunchPhase.outside,
        PunchPhase.error,
      });
      expect(
        s100In.phase,
        PunchPhase.receipt,
        reason: '4c record got ${s100In.phase}: ${s100In.message}',
      );
      expect(s100In.receipt?.branchName, 'PhoneA Branch 100m');
      await bloc100In.close();

      // 4d. 100m branch OUT with exact same 40m reading -> ACCEPTED + branch_name preserved
      final loc100Out = _DeterministicLocation(reading40m);
      final bloc100Out = PunchBloc(
        repository: punchRepo1,
        locationGateway: loc100Out,
        connectivity: _AlwaysOnline(),
      );
      bloc100Out.add(PunchStarted(action: PunchAction.out));
      bloc100Out.add(PunchSubmitted(employeeCode: emp100OutCode, pin: pin));
      final p100Out = await _waitForPhase(bloc100Out, {
        PunchPhase.needLocation,
        PunchPhase.error,
      });
      expect(
        p100Out.phase,
        PunchPhase.needLocation,
        reason: '4d prepare got ${p100Out.phase}: ${p100Out.message}',
      );
      expect(p100Out.allowedRadiusM, 100);
      bloc100Out.add(PunchLocationConfirmed());
      final s100Out = await _waitForPhase(bloc100Out, {
        PunchPhase.receipt,
        PunchPhase.outside,
        PunchPhase.error,
      });
      expect(
        s100Out.phase,
        PunchPhase.receipt,
        reason: '4d record got ${s100Out.phase}: ${s100Out.message}',
      );
      expect(s100Out.receipt?.branchName, 'PhoneA Branch 100m');
      await bloc100Out.close();

      // 4e. Stale challenge policy_changed mid-flow (prepare at 100m -> manager lowers to 25m -> record returns policy_changed with 25m)
      final staleReqId = const Uuid().v4();
      final stalePrep = await punchRepo1.prepare(
        requestId: staleReqId,
        employeeCode: empGpsOffCode,
        pin: pin,
        action: PunchAction.inn,
      );
      expect(stalePrep.allowedRadiusM, 100);

      final b100Before = (await orgRepo1.listBranches(
        companyId,
      )).firstWhere((b) => b.id == branch100Id);
      final b100Lowered = await orgRepo1.saveBranch(
        companyId: companyId,
        branchId: branch100Id,
        name: b100Before.name,
        latitude: 30.0444,
        longitude: 31.2357,
        verificationRadiusM: 25,
        expectedVersion: b100Before.version,
      );
      expect(b100Lowered.verificationRadiusM, 25);

      await expectLater(
        () => punchRepo1.record(
          requestId: staleReqId,
          challenge: stalePrep.challenge!,
          location: reading40m,
        ),
        throwsA(
          isA<AppFailure>()
              .having((f) => f.code, 'code', 'policy_changed')
              .having((f) => f.allowedRadiusM, 'radius', 25),
        ),
      );

      // 4f. T14 GPS disabled skips location capture completely (0 reads)
      await sessionRepo.control(
        companyId: companyId,
        branchId: branch100Id,
        action: 'start',
        continuous: true,
        requiresQr: false,
        requiresLocation: false,
      );
      final locDisabled = _DeterministicLocation(reading40m);
      final blocGpsOff = PunchBloc(
        repository: punchRepo1,
        locationGateway: locDisabled,
        connectivity: _AlwaysOnline(),
      );
      blocGpsOff.add(PunchStarted(action: PunchAction.inn));
      blocGpsOff.add(PunchSubmitted(employeeCode: empGpsOffCode, pin: pin));
      final sGpsOff = await _waitForPhase(blocGpsOff, {
        PunchPhase.receipt,
        PunchPhase.error,
      });
      expect(sGpsOff.phase, PunchPhase.receipt);
      expect(locDisabled.reads, 0);
      await blocGpsOff.close();

      // 5. T12: Concurrent duplicate submission race from two independent clients
      final reqA = const Uuid().v4();
      final reqB = const Uuid().v4();
      final prepA = await punchRepo1.prepare(
        requestId: reqA,
        employeeCode: empRaceCode,
        pin: pin,
        action: PunchAction.inn,
      );
      final prepB = await punchRepo2.prepare(
        requestId: reqB,
        employeeCode: empRaceCode,
        pin: pin,
        action: PunchAction.inn,
      );
      final raceResults = await Future.wait<Object>([
        punchRepo1
            .record(requestId: reqA, challenge: prepA.challenge!)
            .then<Object>((r) => r)
            .catchError((Object e) => e),
        punchRepo2
            .record(requestId: reqB, challenge: prepB.challenge!)
            .then<Object>((r) => r)
            .catchError((Object e) => e),
      ]);
      final raceAccepted = raceResults.whereType<PunchReceipt>().length;
      final raceRejected = raceResults.whereType<AppFailure>().toList();
      expect(raceAccepted, 1);
      expect(raceRejected.length, 1);

      // 6. Q16: Manager cold-boot fail-closed lock, unlock, and immediate lock on backgrounding
      final sessionBloc = SessionBloc(
        authRepository: deps.authRepository,
        biometricGateway: _StubBiometric(),
      );
      sessionBloc.add(const SessionEvent.started());
      final bootedLocked = await sessionBloc.stream
          .firstWhere(
            (s) =>
                s.status == AuthStatus.locked ||
                s.status == AuthStatus.authenticated,
          )
          .timeout(const Duration(seconds: 10));
      if (bootedLocked.status == AuthStatus.locked) {
        sessionBloc.add(const SessionEvent.unlockRequested());
        await sessionBloc.stream
            .firstWhere((s) => s.status == AuthStatus.authenticated)
            .timeout(const Duration(seconds: 10));
      }
      sessionBloc.add(const SessionEvent.backgrounded());
      final locked = await sessionBloc.stream
          .firstWhere((s) => s.status == AuthStatus.locked)
          .timeout(const Duration(seconds: 5));
      expect(locked.status, AuthStatus.locked);
      await sessionBloc.close();
    } finally {
      await secondClient.dispose();
      await deps.authRepository.signOut();
    }
  });

  test('T26 concurrent correction race requires review fixture', () async {
    if (!configured) {
      markTestSkipped(
        'T26 not executed: acceptance fixture environment is incomplete',
      );
      return;
    }
    if (reviewId.isEmpty) {
      markTestSkipped(
        'T26 not executed: DAWAM_ACC_REVIEW_ID is empty; missing fixture is not a pass',
      );
      return;
    }

    final config = AppConfig.fromEnvironment();
    expect(
      config.supabaseUrl.contains('127.0.0.1'),
      isTrue,
      reason: 'T26 must target an isolated local backend',
    );

    final deps = AppDependencies.production(config: config);
    await deps.gateway.initialize();
    final secondClient = SupabaseClient(
      config.supabaseUrl,
      config.supabaseAnonKey,
    );
    final secondGateway = _ClientGateway(config, secondClient);

    try {
      await deps.authRepository.signIn(email: email, password: password);
      await secondClient.auth.signInWithPassword(
        email: email,
        password: password,
      );

      final reviewRepo1 = SupabaseReviewRepository(deps.gateway);
      final reviewRepo2 = SupabaseReviewRepository(secondGateway);
      final detail1 = await reviewRepo1.load(companyId, reviewId);
      final detail2 = await reviewRepo2.load(companyId, reviewId);
      expect(detail1.version, detail2.version);

      final amendResults = await Future.wait<Object>([
        reviewRepo1
            .amend(
              companyId: companyId,
              reviewId: reviewId,
              localDate: detail1.workday,
              newExitHm: '17:00',
              reason: 'Client 1 concurrent correction',
              expectedVersion: detail1.version,
              preview: detail1,
            )
            .then<Object>((r) => r)
            .catchError((Object e) => e),
        reviewRepo2
            .amend(
              companyId: companyId,
              reviewId: reviewId,
              localDate: detail2.workday,
              newExitHm: '17:15',
              reason: 'Client 2 concurrent correction',
              expectedVersion: detail2.version,
              preview: detail2,
            )
            .then<Object>((r) => r)
            .catchError((Object e) => e),
      ]);
      final amendOk = amendResults.whereType<DateTime>().length;
      final amendConflicts = amendResults
          .whereType<AppFailure>()
          .where((f) => f.kind == FailureKind.conflict)
          .length;
      expect(amendOk, 1);
      expect(amendConflicts, 1);

      final refreshed = await reviewRepo1.load(companyId, reviewId);
      expect(refreshed.version, detail1.version + 1);
      expect(refreshed.checkInHm, detail1.checkInHm);
      expect(refreshed.punchId, detail1.punchId);
      expect(refreshed.checkOutHm, isNot(detail1.checkOutHm));
    } finally {
      await secondClient.dispose();
      await deps.authRepository.signOut();
    }
  });
}
