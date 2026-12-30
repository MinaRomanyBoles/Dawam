import 'package:dawam/app/app.dart';
import 'package:dawam/core/network/app_failure.dart';
import 'package:dawam/features/attendance/data/punch_receipt_dto.dart';
import 'package:dawam/features/attendance/domain/punch_models.dart';
import 'package:dawam/features/attendance/domain/punch_repository.dart';
import 'package:dawam/features/attendance/presentation/bloc/punch_bloc.dart';
import 'package:dawam/features/attendance/presentation/pages/punch_receipt_page.dart';
import 'package:dawam/features/attendance/presentation/pages/unknown_outcome_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fakes.dart';

class _ReplayReceiptRepository implements PunchRepository {
  _ReplayReceiptRepository({
    this.prepareReplayReceipt,
    this.recoverReceipt,
    this.recordThrowsUnknown = false,
  });

  final PunchReceipt? prepareReplayReceipt;
  final PunchReceipt? recoverReceipt;
  bool recordThrowsUnknown;

  @override
  Future<PreparePunchResult> prepare({
    required String requestId,
    required String employeeCode,
    required String pin,
    required PunchAction action,
    String? branchToken,
  }) async {
    if (prepareReplayReceipt != null) {
      return PreparePunchResult(
        requestId: requestId,
        existingReceipt: prepareReplayReceipt,
      );
    }
    return PreparePunchResult(
      requestId: requestId,
      challenge: 'challenge-1',
      requiresQr: false,
      requiresLocation: false,
    );
  }

  @override
  Future<PunchReceipt> record({
    required String requestId,
    required String challenge,
    String? branchToken,
    LocationReading? location,
  }) async {
    if (recordThrowsUnknown) {
      throw const AppFailure(
        FailureKind.unknownOutcome,
        'connection lost',
        code: 'unknown_outcome',
      );
    }
    return recoverReceipt!;
  }

  @override
  Future<PunchReceipt?> recover({
    required String requestId,
    required String employeeCode,
    required String pin,
    required PunchAction action,
  }) async {
    return recoverReceipt;
  }
}

void main() {
  test('PunchReceiptDto preserves branch_name and employee_code', () {
    final dto = PunchReceiptDto.fromJson(const {
      'request_id': 'req-1',
      'punch_id': 'p-1',
      'action': 'IN',
      'occurred_at': '2026-12-26T08:00:00Z',
      'employee_code': '000001',
      'branch_name': 'Cairo HQ',
    });
    expect(dto.branchName, 'Cairo HQ');
    expect(dto.employeeCode, '000001');
  });

  test(
    'prepare replay returns complete receipt including branchName',
    () async {
      final expected = PunchReceipt(
        requestId: 'req-replay',
        punchId: 'punch-1',
        action: PunchAction.inn,
        occurredAt: DateTime.utc(2026, 12, 26, 8),
        employeeCode: '000001',
        branchName: 'Cairo HQ',
      );
      final repo = _ReplayReceiptRepository(prepareReplayReceipt: expected);
      final bloc = PunchBloc(
        repository: repo,
        locationGateway: FakeLocationGateway(),
      );
      bloc.add(PunchStarted());
      await Future<void>.delayed(Duration.zero);
      bloc.add(PunchSubmitted(employeeCode: '000001', pin: '123456'));
      await bloc.stream.firstWhere((s) => s.phase == PunchPhase.receipt);

      expect(bloc.state.receipt?.punchId, 'punch-1');
      expect(bloc.state.receipt?.branchName, 'Cairo HQ');
      expect(bloc.state.receipt?.employeeCode, '000001');
      await bloc.close();
    },
  );

  testWidgets(
    'unknown-outcome recovery displays accessible receipt details',
    (tester) async {
      final semantics = tester.ensureSemantics();
      addTearDown(semantics.dispose);

      final recovered = PunchReceipt(
        requestId: 'req-recover',
        punchId: 'punch-99',
        action: PunchAction.inn,
        occurredAt: DateTime.utc(2026, 12, 26, 9, 15),
        employeeCode: '000001',
        branchName: 'Alexandria Branch',
      );
      final repo = _ReplayReceiptRepository(
        recordThrowsUnknown: true,
        recoverReceipt: recovered,
      );

      await tester.pumpWidget(
        DawamApp(
          dependencies: fakeDependencies(punchRepository: repo),
          locale: const Locale('en'),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Record attendance'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(0), '000001');
      await tester.enterText(find.byType(TextField).at(1), '123456');
      await tester.tap(find.text('Confirm check-in'));
      await tester.pumpAndSettle();

      expect(find.byType(UnknownOutcomePage), findsOneWidget);
      await tester.enterText(find.byType(TextField).at(0), '000001');
      await tester.enterText(find.byType(TextField).at(1), '123456');
      await tester.tap(find.text('Check previous attempt'));
      await tester.pumpAndSettle();

      expect(find.byType(PunchReceiptPage), findsOneWidget);
      expect(find.text('Alexandria Branch'), findsOneWidget);
      expect(find.text('000001'), findsOneWidget);

      final titleSemantics = tester.getSemantics(find.text('Checked in'));
      expect(titleSemantics.hasFlag(SemanticsFlag.isHeader), isTrue);
      expect(titleSemantics.hasFlag(SemanticsFlag.isLiveRegion), isTrue);
      final content = tester.getSize(find.byType(ListView));
      expect(content.width, lessThanOrEqualTo(560));
    },
  );
}
