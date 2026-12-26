import 'package:dawam/core/network/app_failure.dart';
import 'package:dawam/features/attendance/domain/punch_models.dart';
import 'package:dawam/features/attendance/presentation/bloc/punch_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'scripted_punch.dart';

void main() {
  Future<PunchBloc> submit({
    required ScriptedPunchRepository repo,
    String? branchToken,
    PunchAction action = PunchAction.inn,
  }) async {
    final bloc = PunchBloc(
      repository: repo,
      locationGateway: ScriptedLocationGateway(),
    );
    bloc.add(PunchStarted(action: action, branchToken: branchToken));
    await Future<void>.delayed(Duration.zero);
    bloc.add(PunchSubmitted(employeeCode: '000001', pin: '123456'));
    return bloc;
  }

  Future<void> waitSettled(PunchBloc bloc) async {
    await bloc.stream.firstWhere(
      (state) =>
          state.phase == PunchPhase.receipt ||
          state.phase == PunchPhase.needQr ||
          state.phase == PunchPhase.needLocation ||
          state.phase == PunchPhase.error ||
          state.phase == PunchPhase.unknown,
    );
  }

  for (final action in [PunchAction.inn, PunchAction.out]) {
    test(
      '${action.wire} with pre-supplied QR and no GPS records once after submit',
      () async {
        final repo = ScriptedPunchRepository(
          requiresQr: true,
          requiresLocation: false,
        );
        final bloc = await submit(
          repo: repo,
          branchToken: 'branch-token',
          action: action,
        );
        await waitSettled(bloc);
        expect(bloc.state.phase, PunchPhase.receipt);
        expect(repo.recordedIds, hasLength(1));
        await bloc.close();
      },
    );

    test(
      '${action.wire} with QR required and no token waits for an explicit scan',
      () async {
        final repo = ScriptedPunchRepository(
          requiresQr: true,
          requiresLocation: false,
        );
        final bloc = await submit(repo: repo, action: action);
        await waitSettled(bloc);
        expect(bloc.state.phase, PunchPhase.needQr);
        expect(repo.recordedIds, isEmpty);
        bloc.add(PunchQrCaptured('branch-token'));
        await bloc.stream.firstWhere(
          (state) => state.phase == PunchPhase.receipt,
        );
        expect(repo.recordedIds, hasLength(1));
        await bloc.close();
      },
    );

    test(
      '${action.wire} without QR or GPS records once after submit',
      () async {
        final repo = ScriptedPunchRepository(
          requiresQr: false,
          requiresLocation: false,
        );
        final bloc = await submit(repo: repo, action: action);
        await waitSettled(bloc);
        expect(bloc.state.phase, PunchPhase.receipt);
        expect(repo.recordedIds, hasLength(1));
        await bloc.close();
      },
    );

    test(
      '${action.wire} with GPS and no QR waits for location confirmation',
      () async {
        final repo = ScriptedPunchRepository(
          requiresQr: false,
          requiresLocation: true,
        );
        final bloc = await submit(repo: repo, action: action);
        await waitSettled(bloc);
        expect(bloc.state.phase, PunchPhase.needLocation);
        expect(repo.recordedIds, isEmpty);
        bloc.add(PunchLocationConfirmed());
        await bloc.stream.firstWhere(
          (state) => state.phase == PunchPhase.receipt,
        );
        expect(repo.recordedIds, hasLength(1));
        await bloc.close();
      },
    );

    test(
      '${action.wire} with QR and GPS and no token waits for scan then location',
      () async {
        final repo = ScriptedPunchRepository(
          requiresQr: true,
          requiresLocation: true,
        );
        final bloc = await submit(repo: repo, action: action);
        await waitSettled(bloc);
        expect(bloc.state.phase, PunchPhase.needQr);
        expect(repo.recordedIds, isEmpty);
        bloc.add(PunchQrCaptured('branch-token'));
        await bloc.stream.firstWhere(
          (state) => state.phase == PunchPhase.needLocation,
        );
        expect(repo.recordedIds, isEmpty);
        bloc.add(PunchLocationConfirmed());
        await bloc.stream.firstWhere(
          (state) => state.phase == PunchPhase.receipt,
        );
        expect(repo.recordedIds, hasLength(1));
        await bloc.close();
      },
    );

    test(
      '${action.wire} with QR and GPS records only after both evidences',
      () async {
        final repo = ScriptedPunchRepository(
          requiresQr: true,
          requiresLocation: true,
        );
        final bloc = await submit(
          repo: repo,
          branchToken: 'branch-token',
          action: action,
        );
        await waitSettled(bloc);
        expect(bloc.state.phase, PunchPhase.needLocation);
        expect(repo.recordedIds, isEmpty);
        bloc.add(PunchLocationConfirmed());
        await bloc.stream.firstWhere(
          (state) => state.phase == PunchPhase.receipt,
        );
        expect(repo.recordedIds, hasLength(1));
        await bloc.close();
      },
    );
  }

  test('opening a branch token alone does not record a punch', () async {
    final repo = ScriptedPunchRepository(
      requiresQr: true,
      requiresLocation: false,
    );
    final bloc = PunchBloc(
      repository: repo,
      locationGateway: ScriptedLocationGateway(),
    );
    bloc.add(PunchStarted(branchToken: 'branch-token'));
    await Future<void>.delayed(Duration.zero);
    bloc.add(PunchQrCaptured('branch-token'));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(repo.preparedIds, isEmpty);
    expect(repo.recordedIds, isEmpty);
    expect(bloc.state.phase, PunchPhase.editing);
    await bloc.close();
  });

  test(
    'prepare qr_required waits for a later scan without recording',
    () async {
      final repo = ScriptedPunchRepository(
        prepareFailure: const AppFailure(
          FailureKind.validation,
          'qr_required',
          code: 'qr_required',
        ),
        requiresQr: true,
        requiresLocation: false,
      );
      final bloc = await submit(repo: repo);
      await waitSettled(bloc);
      expect(bloc.state.phase, PunchPhase.needQr);
      expect(repo.recordedIds, isEmpty);
      repo.prepareFailure = null;
      bloc.add(PunchQrCaptured('branch-token'));
      await bloc.stream.firstWhere(
        (state) => state.phase == PunchPhase.receipt,
      );
      expect(repo.recordedIds, hasLength(1));
      await bloc.close();
    },
  );
}
