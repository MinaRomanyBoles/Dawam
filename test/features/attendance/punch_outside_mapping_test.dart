import 'package:dawam/core/network/app_failure.dart';
import 'package:dawam/features/attendance/domain/punch_models.dart';
import 'package:dawam/features/attendance/presentation/bloc/punch_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'scripted_punch.dart';

void main() {
  Future<PunchBloc> rejectWith(
    String code, {
    double? distanceM,
    PunchAction action = PunchAction.inn,
    LocationGatewayFailure? locationFailure,
    bool permission = true,
  }) async {
    final repo = ScriptedPunchRepository(
      recordFailure: AppFailure(
        FailureKind.validation,
        code,
        code: code,
        distanceM: distanceM,
      ),
    );
    final bloc = PunchBloc(
      repository: repo,
      locationGateway: ScriptedLocationGateway(
        allowed: permission,
        failure: locationFailure?.failure,
      ),
    );
    bloc.add(PunchStarted(action: action));
    await Future<void>.delayed(Duration.zero);
    bloc.add(PunchSubmitted(employeeCode: '000001', pin: '123456'));
    await bloc.stream.firstWhere(
      (state) => state.phase == PunchPhase.needLocation,
    );
    bloc.add(PunchLocationConfirmed());
    await bloc.stream.firstWhere(
      (state) =>
          state.phase == PunchPhase.outside ||
          state.phase == PunchPhase.error ||
          state.phase == PunchPhase.unknown,
    );
    return bloc;
  }

  test('server location_outside maps to S03 outside phase for IN', () async {
    final bloc = await rejectWith('location_outside', distanceM: 50.01);
    expect(bloc.state.phase, PunchPhase.outside);
    expect(bloc.state.action, PunchAction.inn);
    expect(bloc.state.distanceM, closeTo(50.01, 0.0001));
    expect(bloc.state.message, 'location_outside');
    expect(bloc.state.message!.contains('30.'), isFalse);
    await bloc.close();
  });

  test('server location_outside maps to S03 outside phase for OUT', () async {
    final bloc = await rejectWith('location_outside', action: PunchAction.out);
    expect(bloc.state.phase, PunchPhase.outside);
    expect(bloc.state.action, PunchAction.out);
    await bloc.close();
  });

  test('legacy outside_range still maps to outside', () async {
    final bloc = await rejectWith('outside_range');
    expect(bloc.state.phase, PunchPhase.outside);
    await bloc.close();
  });

  test('stale location stays distinct from outside range', () async {
    final bloc = await rejectWith('location_stale');
    expect(bloc.state.phase, isNot(PunchPhase.outside));
    expect(bloc.state.message, 'location_stale');
    await bloc.close();
  });

  test('permission denial stays distinct from disabled location', () async {
    final denied = PunchBloc(
      repository: ScriptedPunchRepository(),
      locationGateway: ScriptedLocationGateway(allowed: false),
    );
    denied.add(PunchStarted());
    await Future<void>.delayed(Duration.zero);
    denied.add(PunchSubmitted(employeeCode: '000001', pin: '123456'));
    await denied.stream.firstWhere(
      (state) => state.phase == PunchPhase.needLocation,
    );
    denied.add(PunchLocationConfirmed());
    await denied.stream.firstWhere((state) => state.phase == PunchPhase.error);
    expect(denied.state.message, 'location_denied');
    await denied.close();

    final disabled = PunchBloc(
      repository: ScriptedPunchRepository(),
      locationGateway: ScriptedLocationGateway(
        failure: const AppFailure(
          FailureKind.validation,
          'location_disabled',
          code: 'location_disabled',
        ),
      ),
    );
    disabled.add(PunchStarted());
    await Future<void>.delayed(Duration.zero);
    disabled.add(PunchSubmitted(employeeCode: '000001', pin: '123456'));
    await disabled.stream.firstWhere(
      (state) => state.phase == PunchPhase.needLocation,
    );
    disabled.add(PunchLocationConfirmed());
    await disabled.stream.firstWhere(
      (state) => state.phase == PunchPhase.error,
    );
    expect(disabled.state.message, 'location_disabled');
    expect(disabled.state.phase, isNot(PunchPhase.outside));
    await disabled.close();
  });

  test('weak accuracy stays distinct and does not open S03', () async {
    final bloc = PunchBloc(
      repository: ScriptedPunchRepository(),
      locationGateway: ScriptedLocationGateway(
        failure: const AppFailure(
          FailureKind.validation,
          'location_weak',
          code: 'location_weak',
        ),
      ),
    );
    bloc.add(PunchStarted());
    await Future<void>.delayed(Duration.zero);
    bloc.add(PunchSubmitted(employeeCode: '000001', pin: '123456'));
    await bloc.stream.firstWhere(
      (state) => state.phase == PunchPhase.needLocation,
    );
    bloc.add(PunchLocationConfirmed());
    await bloc.stream.firstWhere((state) => state.phase == PunchPhase.error);
    expect(bloc.state.message, 'location_weak');
    expect(bloc.state.phase, isNot(PunchPhase.outside));
    await bloc.close();
  });

  test('unknown outcome keeps the same request id for recover', () async {
    final repo = ScriptedPunchRepository(
      recordFailure: const AppFailure(
        FailureKind.unknownOutcome,
        'The server response was not received.',
        code: 'unknown_outcome',
      ),
    );
    final bloc = PunchBloc(
      repository: repo,
      locationGateway: ScriptedLocationGateway(),
    );
    bloc.add(PunchStarted());
    await Future<void>.delayed(Duration.zero);
    bloc.add(PunchSubmitted(employeeCode: '000001', pin: '123456'));
    await bloc.stream.firstWhere(
      (state) => state.phase == PunchPhase.needLocation,
    );
    bloc.add(PunchLocationConfirmed());
    await bloc.stream.firstWhere((state) => state.phase == PunchPhase.unknown);
    expect(bloc.state.pin, isEmpty);
    expect(bloc.state.employeeCode, isEmpty);
    final original = bloc.state.requestId;
    bloc.add(PunchRecoverRequested(employeeCode: '000001', pin: '123456'));
    await bloc.stream.firstWhere((state) => !state.busy);
    expect(repo.recoveredIds, [original]);
    expect(bloc.state.requestId, original);
    expect(bloc.state.phase, PunchPhase.unknown);
    repo.recordFailure = null;
    repo.recoverReceipt = PunchReceipt(
      requestId: original!,
      punchId: 'punch-1',
      action: PunchAction.inn,
      occurredAt: DateTime.utc(2026, 3, 2, 7, 5),
      employeeCode: '000001',
    );
    bloc.add(PunchRecoverRequested(employeeCode: '000001', pin: '123456'));
    await bloc.stream.firstWhere((state) => state.phase == PunchPhase.receipt);
    expect(bloc.state.requestId, original);
    expect(repo.recoveredIds, [original, original]);
    expect(bloc.state.pin, isEmpty);
    await bloc.close();
  });

  test('definitive outside rejection retries with a new request id', () async {
    final repo = ScriptedPunchRepository(
      recordFailure: const AppFailure(
        FailureKind.validation,
        'location_outside',
        code: 'location_outside',
        distanceM: 72.4,
      ),
    );
    final bloc = PunchBloc(
      repository: repo,
      locationGateway: ScriptedLocationGateway(),
    );
    bloc.add(PunchStarted(action: PunchAction.out));
    await Future<void>.delayed(Duration.zero);
    bloc.add(PunchSubmitted(employeeCode: '000001', pin: '123456'));
    await bloc.stream.firstWhere(
      (state) => state.phase == PunchPhase.needLocation,
    );
    bloc.add(PunchLocationConfirmed());
    await bloc.stream.firstWhere((state) => state.phase == PunchPhase.outside);
    final firstId = bloc.state.requestId;
    expect(bloc.state.pin, isEmpty);
    expect(bloc.state.employeeCode, isEmpty);
    repo.recordFailure = null;
    bloc.add(PunchRetryAfterRejection());
    await bloc.stream.firstWhere((state) => state.phase == PunchPhase.editing);
    expect(bloc.state.action, PunchAction.out);
    expect(bloc.state.requestId, isNot(firstId));
    expect(bloc.state.pin, isEmpty);
    bloc.add(PunchSubmitted(employeeCode: '000001', pin: '123456'));
    await bloc.stream.firstWhere(
      (state) => state.phase == PunchPhase.needLocation,
    );
    bloc.add(PunchLocationConfirmed());
    await bloc.stream.firstWhere((state) => state.phase == PunchPhase.receipt);
    expect(repo.recordedIds, hasLength(2));
    expect(repo.recordedIds.last, isNot(firstId));
    await bloc.close();
  });
}

class LocationGatewayFailure {
  const LocationGatewayFailure(this.failure);
  final AppFailure failure;
}
