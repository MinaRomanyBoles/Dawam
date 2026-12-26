import 'dart:async';

import 'package:dawam/app/app.dart';
import 'package:dawam/app/app_link_source.dart';
import 'package:dawam/core/network/app_failure.dart';
import 'package:dawam/features/attendance/presentation/bloc/punch_bloc.dart';
import 'package:dawam/features/attendance/presentation/pages/punch_page.dart';
import 'package:dawam/features/attendance/presentation/pages/punch_receipt_page.dart';
import 'package:dawam/features/attendance/presentation/pages/scan_qr_page.dart';
import 'package:dawam/features/attendance/presentation/pages/unknown_outcome_page.dart';
import 'package:dawam/features/attendance/presentation/pages/verify_location_page.dart';
import 'package:dawam/features/attendance/presentation/pages/welcome_page.dart';
import 'package:dawam/features/auth/domain/session_models.dart';
import 'package:dawam/features/auth/presentation/pages/lock_page.dart';
import 'package:dawam/features/auth/presentation/pages/sign_in_page.dart';
import 'package:dawam/features/sessions/presentation/pages/branch_link_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../features/attendance/scripted_punch.dart';
import '../support/fakes.dart';

class _FakeAppLinkSource implements AppLinkSource {
  _FakeAppLinkSource({this.initial});

  Uri? initial;
  final controller = StreamController<Uri>.broadcast();

  @override
  Stream<Uri> get uriLinkStream => controller.stream;

  @override
  Future<Uri?> getInitialLink() async => initial;

  void emit(Uri uri) => controller.add(uri);

  Future<void> dispose() => controller.close();
}

void main() {
  Future<void> expectEmployeePath(
    WidgetTester tester,
    ScriptedPunchRepository repo, {
    int expectedPrepared = 0,
    int expectedRecorded = 0,
  }) async {
    expect(find.byType(ManagerLockPage), findsNothing);
    expect(find.byType(ManagerSignInPage), findsNothing);
    expect(find.byType(PunchReceiptPage), findsNothing);
    expect(repo.preparedIds, hasLength(expectedPrepared));
    expect(repo.recordedIds, hasLength(expectedRecorded));
    expect(
      find.byType(BranchLinkPage).evaluate().isNotEmpty ||
          find.byType(PunchPage).evaluate().isNotEmpty,
      isTrue,
    );
  }

  testWidgets(
    'cold start dawam://branch initialLink stays on employee path and does not punch',
    (tester) async {
      final repo = ScriptedPunchRepository(requiresQr: true);
      final links = _FakeAppLinkSource(
        initial: Uri.parse('dawam://branch?token=cold-branch-token'),
      );
      addTearDown(links.dispose);
      await tester.pumpWidget(
        DawamApp(
          dependencies: fakeDependencies(punchRepository: repo),
          linkSource: links,
          locale: const Locale('en'),
        ),
      );
      await tester.pumpAndSettle();
      await expectEmployeePath(tester, repo);
      final bloc = tester.element(find.byType(PunchPage)).read<PunchBloc>();
      expect(bloc.state.branchToken, 'cold-branch-token');
      expect(bloc.state.phase, PunchPhase.editing);
    },
  );

  testWidgets(
    'warm start dawam://branch stream link selects branch without punching',
    (tester) async {
      final repo = ScriptedPunchRepository(requiresQr: true);
      final links = _FakeAppLinkSource();
      addTearDown(links.dispose);
      await tester.pumpWidget(
        DawamApp(
          dependencies: fakeDependencies(punchRepository: repo),
          linkSource: links,
          locale: const Locale('en'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(WelcomePage), findsOneWidget);

      links.emit(Uri.parse('dawam://branch?token=warm-branch-token'));
      await tester.pumpAndSettle();
      await expectEmployeePath(tester, repo);
      final bloc = tester.element(find.byType(PunchPage)).read<PunchBloc>();
      expect(bloc.state.branchToken, 'warm-branch-token');
    },
  );

  testWidgets(
    'branch link with a locked manager stays on employee path and never unlocks manager',
    (tester) async {
      final repo = ScriptedPunchRepository(requiresQr: true);
      final links = _FakeAppLinkSource();
      addTearDown(links.dispose);
      final auth = FakeAuthRepository()
        ..user = const ManagerIdentity(
          userId: 'u1',
          email: 'manager@example.test',
          emailConfirmed: true,
        );
      await tester.pumpWidget(
        DawamApp(
          dependencies: fakeDependencies(auth: auth, punchRepository: repo),
          linkSource: links,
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

      links.emit(Uri.parse('dawam://branch?token=host-branch-token'));
      await tester.pumpAndSettle();

      expect(
        router.routerDelegate.currentConfiguration.uri.path,
        isNot('/auth/lock'),
      );
      await expectEmployeePath(tester, repo);
    },
  );

  testWidgets(
    'prior qr_required submit + Back on scanner clears secrets and external link never auto-submits',
    (tester) async {
      final repo = ScriptedPunchRepository(
        requiresQr: true,
        requiresLocation: false,
        prepareFailure: const AppFailure(
          FailureKind.validation,
          'qr_required',
          code: 'qr_required',
        ),
      );
      final links = _FakeAppLinkSource();
      addTearDown(links.dispose);
      await tester.pumpWidget(
        DawamApp(
          dependencies: fakeDependencies(punchRepository: repo),
          linkSource: links,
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

      expect(find.byType(ScanQrPage), findsOneWidget);
      expect(repo.preparedIds, hasLength(1));
      expect(repo.recordedIds, isEmpty);

      // Back out of scanner: sensitive abandoned state must be cleared.
      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();
      expect(find.byType(WelcomePage), findsOneWidget);

      final bloc = tester.element(find.byType(WelcomePage)).read<PunchBloc>();
      expect(bloc.state.employeeCode, isEmpty);
      expect(bloc.state.pin, isEmpty);
      expect(bloc.state.challenge, isNull);

      // Even if prepare would now succeed, opening an external branch link must
      // ONLY select the branch and NEVER auto-submit stale credentials.
      repo.prepareFailure = null;
      links.emit(Uri.parse('dawam://branch?token=fresh-external-token'));
      await tester.pumpAndSettle();

      await expectEmployeePath(
        tester,
        repo,
        expectedPrepared: 1,
        expectedRecorded: 0,
      );
      expect(bloc.state.branchToken, 'fresh-external-token');
      expect(bloc.state.employeeCode, isEmpty);
      expect(bloc.state.pin, isEmpty);
    },
  );

  testWidgets(
    'external branch link during stale challenge / pending location never calls record',
    (tester) async {
      final repo = ScriptedPunchRepository(
        requiresQr: false,
        requiresLocation: true,
      );
      final location = ScriptedLocationGateway(allowed: false);
      final links = _FakeAppLinkSource();
      addTearDown(links.dispose);
      await tester.pumpWidget(
        DawamApp(
          dependencies: fakeDependencies(
            punchRepository: repo,
            locationGateway: location,
          ),
          linkSource: links,
          locale: const Locale('en'),
        ),
      );
      await tester.pumpAndSettle();

      final bloc = tester.element(find.byType(WelcomePage)).read<PunchBloc>();
      bloc.add(PunchStarted());
      await tester.pump();
      bloc.add(PunchSubmitted(employeeCode: '000001', pin: '123456'));
      await tester.pumpAndSettle();
      // Prepare issued a challenge and asked for location (denied -> back on /punch or VerifyLocationPage).
      expect(repo.preparedIds, hasLength(1));
      expect(repo.recordedIds, isEmpty);

      // Now open an external branch link while stale challenge/secrets existed.
      location.allowed = true;
      links.emit(Uri.parse('dawam://branch?token=second-branch'));
      await tester.pumpAndSettle();

      expect(find.byType(PunchPage), findsOneWidget);
      expect(find.byType(VerifyLocationPage), findsNothing);
      expect(repo.preparedIds, hasLength(1));
      expect(repo.recordedIds, isEmpty);
      expect(bloc.state.challenge, isNull);
      expect(bloc.state.employeeCode, isEmpty);
      expect(bloc.state.pin, isEmpty);
      expect(bloc.state.branchToken, 'second-branch');
    },
  );

  testWidgets(
    'external branch link during unknown outcome preserves original request_id and recovery path',
    (tester) async {
      final repo = ScriptedPunchRepository(
        requiresQr: false,
        requiresLocation: false,
        recordFailure: const AppFailure(
          FailureKind.unknownOutcome,
          'lost connection',
          code: 'unknown_outcome',
        ),
      );
      final links = _FakeAppLinkSource();
      addTearDown(links.dispose);
      await tester.pumpWidget(
        DawamApp(
          dependencies: fakeDependencies(punchRepository: repo),
          linkSource: links,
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
      final bloc = tester
          .element(find.byType(UnknownOutcomePage))
          .read<PunchBloc>();
      final originalRequestId = bloc.state.requestId;
      expect(originalRequestId, isNotNull);
      expect(bloc.state.unresolved, isTrue);

      // Opening an external branch link must NOT discard or replace the unresolved recovery.
      links.emit(Uri.parse('dawam://branch?token=hijack-token'));
      await tester.pumpAndSettle();

      expect(find.byType(UnknownOutcomePage), findsOneWidget);
      expect(bloc.state.phase, PunchPhase.unknown);
      expect(bloc.state.requestId, originalRequestId);
      expect(bloc.state.branchToken, isNot('hijack-token'));
      expect(repo.preparedIds, hasLength(1));
      expect(repo.recordedIds, hasLength(1));
    },
  );

  testWidgets(
    'duplicate initial+stream link is ignored once while later legitimate reuse is honored',
    (tester) async {
      final repo = ScriptedPunchRepository(requiresQr: true);
      final links = _FakeAppLinkSource(
        initial: Uri.parse('dawam://branch?token=reusable-token'),
      );
      addTearDown(links.dispose);
      await tester.pumpWidget(
        DawamApp(
          dependencies: fakeDependencies(punchRepository: repo),
          linkSource: links,
          locale: const Locale('en'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(PunchPage), findsOneWidget);

      final bloc = tester.element(find.byType(PunchPage)).read<PunchBloc>();
      final firstNonce = bloc.state.branchLinkNonce;
      expect(firstNonce, 1);

      // Immediate duplicate echo on stream right after initialLink is skipped.
      links.emit(Uri.parse('dawam://branch?token=reusable-token'));
      await tester.pumpAndSettle();
      expect(bloc.state.branchLinkNonce, firstNonce);

      // User backs out to home, then legitimately opens the SAME branch link again later.
      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();
      expect(find.byType(WelcomePage), findsOneWidget);

      links.emit(Uri.parse('dawam://branch?token=reusable-token'));
      await tester.pumpAndSettle();
      expect(find.byType(PunchPage), findsOneWidget);
      expect(bloc.state.branchToken, 'reusable-token');
      expect(bloc.state.branchLinkNonce, firstNonce + 1);
      expect(repo.preparedIds, isEmpty);
      expect(repo.recordedIds, isEmpty);
    },
  );

  testWidgets('empty branch link shows an employee error and no manager UI', (
    tester,
  ) async {
    final repo = ScriptedPunchRepository();
    final links = _FakeAppLinkSource();
    addTearDown(links.dispose);
    await tester.pumpWidget(
      DawamApp(
        dependencies: fakeDependencies(punchRepository: repo),
        linkSource: links,
        locale: const Locale('en'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(WelcomePage), findsOneWidget);

    links.emit(Uri.parse('dawam://branch'));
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
