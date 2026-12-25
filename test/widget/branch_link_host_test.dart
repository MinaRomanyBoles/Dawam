import 'package:dawam/app/app.dart';
import 'package:dawam/features/attendance/presentation/pages/punch_page.dart';
import 'package:dawam/features/attendance/presentation/pages/punch_receipt_page.dart';
import 'package:dawam/features/attendance/presentation/pages/welcome_page.dart';
import 'package:dawam/features/auth/domain/session_models.dart';
import 'package:dawam/features/auth/presentation/pages/lock_page.dart';
import 'package:dawam/features/auth/presentation/pages/sign_in_page.dart';
import 'package:dawam/features/sessions/presentation/pages/branch_link_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../features/attendance/scripted_punch.dart';
import '../support/fakes.dart';

void main() {
  Future<void> expectEmployeePath(
    WidgetTester tester,
    ScriptedPunchRepository repo,
  ) async {
    expect(find.byType(ManagerLockPage), findsNothing);
    expect(find.byType(ManagerSignInPage), findsNothing);
    expect(find.byType(PunchReceiptPage), findsNothing);
    expect(repo.preparedIds, isEmpty);
    expect(repo.recordedIds, isEmpty);
    expect(
      find.byType(BranchLinkPage).evaluate().isNotEmpty ||
          find.byType(PunchPage).evaluate().isNotEmpty,
      isTrue,
    );
  }

  testWidgets(
    'cold start branch link stays on the employee path and does not punch',
    (tester) async {
      final repo = ScriptedPunchRepository();
      await tester.pumpWidget(
        DawamApp(
          dependencies: fakeDependencies(punchRepository: repo),
          locale: const Locale('en'),
        ),
      );
      await tester.pump();
      GoRouter.of(
        tester.element(find.byType(Navigator)),
      ).go('/branch?token=cold-branch-token');
      await tester.pumpAndSettle();
      await expectEmployeePath(tester, repo);
    },
  );

  testWidgets(
    'warm start branch link stays on the employee path and does not punch',
    (tester) async {
      final repo = ScriptedPunchRepository();
      await tester.pumpWidget(
        DawamApp(
          dependencies: fakeDependencies(punchRepository: repo),
          locale: const Locale('en'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(WelcomePage), findsOneWidget);
      GoRouter.of(
        tester.element(find.byType(Navigator)),
      ).go('/branch?token=warm-branch-token');
      await tester.pumpAndSettle();
      await expectEmployeePath(tester, repo);
    },
  );

  testWidgets(
    'branch link with a locked manager stays on the employee path and does not punch',
    (tester) async {
      final repo = ScriptedPunchRepository();
      final auth = FakeAuthRepository()
        ..user = const ManagerIdentity(
          userId: 'u1',
          email: 'manager@example.test',
          emailConfirmed: true,
        );
      await tester.pumpWidget(
        DawamApp(
          dependencies: fakeDependencies(auth: auth, punchRepository: repo),
          locale: const Locale('en'),
        ),
      );
      await tester.pumpAndSettle();
      await unlockRestoredManager(tester);
      final router = GoRouter.of(tester.element(find.byType(Navigator)));
      router.go('/manager/companies');
      await tester.pumpAndSettle();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.byType(ManagerLockPage), findsOneWidget);

      router.go('/branch?token=host-branch-token');
      await tester.pumpAndSettle();

      expect(
        router.routerDelegate.currentConfiguration.uri.path,
        isNot('/auth/lock'),
      );
      await expectEmployeePath(tester, repo);
    },
  );

  testWidgets('empty branch link shows an employee error and no manager UI', (
    tester,
  ) async {
    final repo = ScriptedPunchRepository();
    await tester.pumpWidget(
      DawamApp(
        dependencies: fakeDependencies(punchRepository: repo),
        locale: const Locale('en'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(WelcomePage), findsOneWidget);

    GoRouter.of(tester.element(find.byType(Navigator))).go('/branch');
    await tester.pumpAndSettle();

    expect(find.text('This link is not valid'), findsOneWidget);
    expect(find.byType(ManagerSignInPage), findsNothing);
    expect(find.byType(PunchReceiptPage), findsNothing);
    expect(repo.preparedIds, isEmpty);
    expect(repo.recordedIds, isEmpty);
  });

  testWidgets(
    'scan page denial or missing camera does not save a punch before submit',
    (tester) async {
      final repo = ScriptedPunchRepository();
      await tester.pumpWidget(
        DawamApp(
          dependencies: fakeDependencies(punchRepository: repo),
          locale: const Locale('en'),
        ),
      );
      await tester.pumpAndSettle();
      GoRouter.of(tester.element(find.byType(Navigator))).go('/punch/scan');
      await tester.pumpAndSettle();
      expect(find.byType(ManagerSignInPage), findsNothing);
      expect(find.byType(PunchReceiptPage), findsNothing);
      expect(repo.preparedIds, isEmpty);
      expect(repo.recordedIds, isEmpty);
    },
  );
}
