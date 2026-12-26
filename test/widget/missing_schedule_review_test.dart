import 'package:dawam/app/app.dart';
import 'package:dawam/features/auth/domain/session_models.dart';
import 'package:dawam/features/reviews/domain/review_models.dart';
import 'package:dawam/features/reviews/presentation/pages/correct_record_page.dart';
import 'package:dawam/features/schedules/presentation/pages/schedules_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../features/reviews/scripted_review.dart';
import '../support/fakes.dart';

void main() {
  testWidgets(
    'missing schedule review sends the manager to schedules instead of an exit punch',
    (tester) async {
      final repo = ScriptedReviewRepository(
        detail: ReviewDetail(
          id: 'r-missing',
          employeeName: 'Test',
          employeeCode: 'DW-1',
          shiftLabel: '2026-03-02',
          checkInHm: '',
          version: 1,
          workday: DateTime.utc(2026, 3, 2),
          candidateLocalDates: [DateTime.utc(2026, 3, 2)],
          kind: 'missing_schedule',
        ),
      );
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
      GoRouter.of(
        tester.element(find.byType(Navigator)),
      ).go('/manager/c1/reviews/r-missing');
      await tester.pumpAndSettle();

      expect(find.byType(CorrectRecordPage), findsOneWidget);
      expect(find.text('Schedule required'), findsOneWidget);
      expect(find.text('New exit time'), findsNothing);
      expect(find.text('Save correction'), findsNothing);
      await tester.tap(find.text('Open work schedules'));
      await tester.pumpAndSettle();
      expect(find.byType(SchedulesPage), findsOneWidget);
      expect(repo.lastHm, isNull);
    },
  );
}
