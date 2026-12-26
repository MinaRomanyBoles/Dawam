import 'dart:async';

import 'package:dawam/app/app.dart';
import 'package:dawam/core/design/aurora_widgets.dart';
import 'package:dawam/core/network/app_failure.dart';
import 'package:dawam/features/auth/domain/session_models.dart';
import 'package:dawam/features/periods/domain/period_models.dart';
import 'package:dawam/features/periods/domain/period_repository.dart';
import 'package:dawam/features/periods/presentation/pages/closed_month_page.dart';
import 'package:dawam/features/periods/presentation/pages/review_closure_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../support/fakes.dart';

class _ScriptedPeriodRepository implements PeriodRepository {
  List<PeriodCheck> checks = const [];
  Completer<List<PeriodCheck>>? checkGate;
  Completer<void>? closeGate;
  AppFailure? closeFailure;
  List<PeriodCheck>? checksAfterCloseFailure;
  int closeCalls = 0;

  ClosedMonthSummary activeClosure = ClosedMonthSummary(
    branchId: 'b1',
    monthLabel: '2026-11',
    closedAt: DateTime.utc(2026, 12, 1, 10),
    closedBy: 'Manager A',
    employeeCount: 3,
    punchCount: 12,
    closureId: 'closure-rev-1',
    revision: 1,
  );
  Completer<ClosedMonthSummary>? closedRecordGate;
  final List<({String closureId, int expectedRevision, String reason})>
  reopenCalls = [];
  bool rev2Reopened = false;

  @override
  Future<List<PeriodCheck>> check(String companyId, String month) async {
    if (checkGate != null) {
      return checkGate!.future;
    }
    return checks;
  }

  @override
  Future<void> close({
    required String companyId,
    required String branchId,
    required String month,
    required int previewVersion,
  }) async {
    closeCalls += 1;
    if (closeGate != null) {
      await closeGate!.future;
    }
    if (closeFailure != null) {
      if (checksAfterCloseFailure != null) {
        checks = checksAfterCloseFailure!;
      }
      throw closeFailure!;
    }
  }

  @override
  Future<ClosedMonthSummary> closedRecord({
    required String companyId,
    required String branchId,
    required String month,
  }) async {
    if (closedRecordGate != null) {
      return closedRecordGate!.future;
    }
    return activeClosure;
  }

  @override
  Future<void> reopen({
    required String companyId,
    required String branchId,
    required String month,
    required String closureId,
    required int expectedRevision,
    required String reason,
  }) async {
    reopenCalls.add((
      closureId: closureId,
      expectedRevision: expectedRevision,
      reason: reason,
    ));
    if (closureId != activeClosure.closureId ||
        expectedRevision != activeClosure.revision) {
      throw const AppFailure(
        FailureKind.conflict,
        'Closure changed',
        code: 'closure_stale',
      );
    }
    if (closureId == 'closure-rev-2') {
      rev2Reopened = true;
    }
  }
}

void main() {
  Future<GoRouter> openManagerRoute(
    WidgetTester tester,
    _ScriptedPeriodRepository periods,
    String route,
  ) async {
    final auth = FakeAuthRepository()
      ..user = const ManagerIdentity(
        userId: 'u1',
        email: 'manager@example.test',
        emailConfirmed: true,
      );
    await tester.pumpWidget(
      DawamApp(
        dependencies: fakeDependencies(auth: auth, periodRepository: periods),
        locale: const Locale('en'),
      ),
    );
    await tester.pumpAndSettle();
    await unlockRestoredManager(tester);
    final router = GoRouter.of(tester.element(find.byType(Navigator)));
    router.go(route);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    return router;
  }

  testWidgets(
    'ClosedMonthPage binds reopen to displayed closureId/revision and blocks stale two-session reopen',
    (tester) async {
      final periods = _ScriptedPeriodRepository();
      final gate = Completer<ClosedMonthSummary>();
      periods.closedRecordGate = gate;

      await openManagerRoute(
        tester,
        periods,
        '/manager/c1/periods/closed?branchId=b1&month=2026-11',
      );
      expect(find.byType(ClosedMonthPage), findsOneWidget);

      // Reopen button is disabled until the closure record loads.
      final buttonBefore = tester.widget<PrimaryButton>(
        find.widgetWithText(PrimaryButton, 'Reopen month'),
      );
      expect(buttonBefore.onPressed, isNull);

      // Client A receives revision 1.
      periods.closedRecordGate = null;
      gate.complete(periods.activeClosure);
      await tester.pumpAndSettle();
      expect(find.text('Revision #1'), findsOneWidget);

      // Meanwhile, Client B reopens rev 1 and closes rev 2 on the server.
      periods.activeClosure = ClosedMonthSummary(
        branchId: 'b1',
        monthLabel: '2026-11',
        closedAt: DateTime.utc(2026, 12, 2, 11),
        closedBy: 'Manager B',
        employeeCount: 3,
        punchCount: 14,
        closureId: 'closure-rev-2',
        revision: 2,
      );

      // Client A attempts to reopen from its stale revision 1 screen.
      await tester.enterText(find.byType(TextField), 'Stale client A reason');
      await tester.tap(find.text('Reopen month'));
      await tester.pumpAndSettle();

      // Bound strictly to rev 1 -> refused, rev 2 stays closed, screen reloads rev 2.
      expect(periods.reopenCalls, hasLength(1));
      expect(periods.reopenCalls.first.closureId, 'closure-rev-1');
      expect(periods.reopenCalls.first.expectedRevision, 1);
      expect(periods.rev2Reopened, isFalse);
      expect(find.text('Revision #2'), findsOneWidget);
      expect(
        find.text(
          'This closure changed in another session. The latest closed record has been reloaded; review it before reopening.',
        ),
        findsOneWidget,
      );
      // Reason field was cleared so reopening rev 2 requires intentional input.
      final reasonField = tester.widget<TextField>(find.byType(TextField));
      expect(reasonField.controller?.text, isEmpty);
    },
  );

  testWidgets(
    'ReviewClosurePage shows localized blocker reasons on close_blocked instead of monthAlreadyClosed',
    (tester) async {
      final periods = _ScriptedPeriodRepository()
        ..checks = const [
          PeriodCheck(
            branchId: 'b1',
            branchName: 'HQ',
            monthLabel: '2026-11',
            blockers: [],
            ready: true,
            closedMonths: [],
            previewVersion: 3,
          ),
        ]
        ..closeFailure = const AppFailure(
          FailureKind.conflict,
          'Month close was blocked.',
          code: 'close_blocked',
        )
        ..checksAfterCloseFailure = const [
          PeriodCheck(
            branchId: 'b1',
            branchName: 'HQ',
            monthLabel: '2026-11',
            blockers: [
              'missing_out|2026-11-10',
              'missing_schedule|2026-11-11',
              'pending_review',
              'shift_not_ended',
            ],
            ready: false,
            closedMonths: [],
            previewVersion: 4,
          ),
        ];

      await openManagerRoute(
        tester,
        periods,
        '/manager/c1/periods/review?branchId=b1&month=2026-11',
      );
      await tester.pumpAndSettle();
      expect(find.byType(ReviewClosurePage), findsOneWidget);

      await tester.tap(find.text('Confirm month closure'));
      await tester.pumpAndSettle();

      // Must NOT misreport close_blocked as monthAlreadyClosed.
      expect(
        find.text(
          'This branch month is already closed. Reopen it before closing again.',
        ),
        findsNothing,
      );
      expect(
        find.text(
          'Month close was blocked by unresolved items. Review the updated checklist below.',
        ),
        findsOneWidget,
      );
      expect(find.text('Missing check-out (2026-11-10)'), findsOneWidget);
      expect(
        find.text('Missing effective work schedule (2026-11-11)'),
        findsOneWidget,
      );
      expect(find.text('Pending attendance review'), findsOneWidget);
      expect(find.text('Shift has not ended yet'), findsOneWidget);
    },
  );

  testWidgets(
    'ReviewClosurePage prevents double close and guards setState after dispose',
    (tester) async {
      final closeGate = Completer<void>();
      final periods = _ScriptedPeriodRepository()
        ..checks = const [
          PeriodCheck(
            branchId: 'b1',
            branchName: 'HQ',
            monthLabel: '2026-11',
            blockers: [],
            ready: true,
            closedMonths: [],
            previewVersion: 3,
          ),
        ]
        ..closeGate = closeGate
        ..closeFailure = const AppFailure(
          FailureKind.conflict,
          'already closed',
          code: 'already_closed',
        );

      final router = await openManagerRoute(
        tester,
        periods,
        '/manager/c1/periods/review?branchId=b1&month=2026-11',
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Confirm month closure'));
      await tester.pump();
      await tester.tap(find.text('Confirm month closure'));
      await tester.pump();
      expect(periods.closeCalls, 1);

      // Navigate away (dispose page) while close is still in flight.
      router.go('/manager/c1/periods');
      await tester.pumpAndSettle();
      closeGate.complete();
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    },
  );
}
