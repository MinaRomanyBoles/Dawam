import 'package:dawam/app/app.dart';
import 'package:dawam/core/network/app_failure.dart';
import 'package:dawam/features/auth/domain/session_models.dart';
import 'package:dawam/features/reviews/presentation/pages/correct_record_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../features/reviews/scripted_review.dart';
import '../support/fakes.dart';

void main() {
  Future<ScriptedReviewRepository> openCorrection(
    WidgetTester tester, {
    required ScriptedReviewRepository repo,
  }) async {
    final auth = FakeAuthRepository()
      ..user = const ManagerIdentity(
        userId: 'u1',
        email: 'manager@example.test',
        emailConfirmed: true,
      );
    await tester.pumpWidget(
      DawamApp(
        dependencies: fakeDependencies(auth: auth, reviewRepository: repo),
        locale: const Locale('en'),
      ),
    );
    await tester.pumpAndSettle();
    await unlockRestoredManager(tester);
    final router = GoRouter.of(tester.element(find.byType(Navigator)));
    router.go('/manager/c1/reviews/${repo.detail.id}');
    await tester.pumpAndSettle();
    expect(find.byType(CorrectRecordPage), findsOneWidget);
    return repo;
  }

  Future<void> saveCorrection(WidgetTester tester) async {
    await tester.tap(find.text('Save correction'));
    await tester.pumpAndSettle();
  }

  testWidgets('overnight missing exit requires an explicit Cairo date', (
    tester,
  ) async {
    final repo = await openCorrection(
      tester,
      repo: ScriptedReviewRepository(detail: overnightMarchDetail()),
    );
    expect(find.text('Effective local date'), findsNothing);
    await tester.enterText(find.byType(TextField).at(0), '06:00');
    await tester.enterText(find.byType(TextField).at(1), 'missed exit');
    await saveCorrection(tester);
    expect(
      find.text('Select the Cairo calendar date for this exit.'),
      findsWidgets,
    );
    expect(repo.lastUtc, isNull);
  });

  testWidgets(
    'selected next-day 06:00 persists as 04:00 UTC on March workday',
    (tester) async {
      final repo = await openCorrection(
        tester,
        repo: ScriptedReviewRepository(detail: overnightMarchDetail()),
      );
      await tester.tap(find.byType(DropdownButton<DateTime>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('2026-04-01').last);
      await tester.pumpAndSettle();
      expect(find.text('Effective local date'), findsOneWidget);
      expect(find.text('2026-04-01'), findsWidgets);
      await tester.enterText(find.byType(TextField).at(0), '06:00');
      await tester.enterText(find.byType(TextField).at(1), 'missed exit');
      await saveCorrection(tester);
      expect(repo.lastLocalDate, DateTime.utc(2026, 4, 1));
      expect(repo.lastUtc, DateTime.utc(2026, 4, 1, 4));
      expect(repo.detail.workday, DateTime.utc(2026, 3, 31));
    },
  );

  testWidgets('closed period keeps the correction unsaved', (tester) async {
    final repo = await openCorrection(
      tester,
      repo: ScriptedReviewRepository(
        detail: overnightMarchDetail(),
        failure: const AppFailure(
          FailureKind.conflict,
          'Period closed.',
          code: 'period_closed',
        ),
      ),
    );
    await tester.tap(find.byType(DropdownButton<DateTime>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2026-04-01').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), '06:00');
    await tester.enterText(find.byType(TextField).at(1), 'missed exit');
    await saveCorrection(tester);
    expect(
      find.text(
        'This month is closed for the branch. Reopen it before correcting.',
      ),
      findsOneWidget,
    );
    expect(repo.lastUtc, isNull);
  });

  testWidgets('partial exit time does not crash the correction form', (
    tester,
  ) async {
    await openCorrection(
      tester,
      repo: ScriptedReviewRepository(detail: dstOctoberDetail()),
    );
    await tester.enterText(find.byType(TextField).at(0), '2');
    await tester.pump();
    expect(find.byType(CorrectRecordPage), findsOneWidget);
    expect(find.text('Save correction'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(0), '23:');
    await tester.pump();
    expect(find.byType(CorrectRecordPage), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(0), '23:30');
    await tester.pump();
    expect(
      find.text(
        'This local time occurs twice. Choose the intended UTC offset.',
      ),
      findsWidgets,
    );
  });

  testWidgets('version conflict asks to reload', (tester) async {
    await openCorrection(
      tester,
      repo: ScriptedReviewRepository(
        detail: overnightMarchDetail(),
        failure: const AppFailure(
          FailureKind.conflict,
          'Version conflict.',
          code: 'version_conflict',
        ),
      ),
    );
    await tester.tap(find.byType(DropdownButton<DateTime>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2026-03-31').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), '22:30');
    await tester.enterText(find.byType(TextField).at(1), 'fix');
    await saveCorrection(tester);
    expect(
      find.text('This record changed on another device. Reload and try again.'),
      findsOneWidget,
    );
  });
}
