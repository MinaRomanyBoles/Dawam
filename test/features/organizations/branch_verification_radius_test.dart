import 'package:dawam/app/company_flow_coordinator.dart';
import 'package:dawam/core/l10n/app_localizations.dart';
import 'package:dawam/core/network/app_failure.dart';
import 'package:dawam/features/attendance/data/punch_error_mapper.dart';
import 'package:dawam/features/attendance/domain/location_gateway.dart';
import 'package:dawam/features/attendance/domain/punch_models.dart';
import 'package:dawam/features/attendance/domain/punch_repository.dart';
import 'package:dawam/features/attendance/presentation/bloc/punch_bloc.dart';
import 'package:dawam/features/attendance/presentation/pages/outside_range_page.dart';
import 'package:dawam/features/attendance/presentation/pages/verify_location_page.dart';
import 'package:dawam/features/organizations/domain/org_models.dart';
import 'package:dawam/features/organizations/domain/organization_repository.dart';
import 'package:dawam/features/organizations/domain/radius_validator.dart';
import 'package:dawam/features/organizations/presentation/pages/companies_branches_page.dart';
import 'package:dawam/features/organizations/presentation/pages/create_company_page.dart';
import 'package:dawam/features/organizations/presentation/pages/edit_branch_page.dart';
import 'package:dawam/features/sessions/domain/branch_session_repository.dart';
import 'package:dawam/features/sessions/domain/session_models.dart';
import 'package:dawam/features/sessions/presentation/pages/branch_session_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

class _RecordingOrgRepository implements OrganizationRepository {
  _RecordingOrgRepository({Map<String, List<BranchSummary>>? branchesByCompany})
    : _branches = branchesByCompany ?? {};

  final Map<String, List<BranchSummary>> _branches;
  int saveCalls = 0;
  int? lastSavedRadius;
  int? lastExpectedVersion;
  int? lastFirstBranchRadius;
  bool failNextSaveWithConflict = false;

  @override
  Future<List<CompanySummary>> listCompanies() async => const [];

  @override
  Future<CompanySummary> createCompany({
    required String name,
    String? firstBranch,
    int? firstBranchRadiusM,
    String? department,
  }) async {
    lastFirstBranchRadius = firstBranchRadiusM;
    return CompanySummary(
      id: 'c-new',
      name: name,
      branchCount: firstBranch == null ? 0 : 1,
    );
  }

  @override
  Future<List<BranchSummary>> listBranches(String companyId) async =>
      List<BranchSummary>.from(_branches[companyId] ?? const []);

  @override
  Future<List<DepartmentSummary>> listDepartments(String companyId) async =>
      const [];

  @override
  Future<BranchSummary> saveBranch({
    required String companyId,
    String? branchId,
    required String name,
    double? latitude,
    double? longitude,
    int? verificationRadiusM,
    int? expectedVersion,
    List<String> departments = const [],
  }) async {
    saveCalls += 1;
    lastSavedRadius = verificationRadiusM;
    lastExpectedVersion = expectedVersion;
    if (failNextSaveWithConflict) {
      failNextSaveWithConflict = false;
      _branches[companyId] = [
        BranchSummary(
          id: branchId ?? 'b1',
          name: '$name (Server)',
          latitude: latitude,
          longitude: longitude,
          verificationRadiusM: 120,
          version: (expectedVersion ?? 1) + 1,
        ),
      ];
      throw const AppFailure(
        FailureKind.conflict,
        'version_conflict',
        code: 'version_conflict',
      );
    }
    return BranchSummary(
      id: branchId ?? 'b-new',
      name: name,
      latitude: latitude,
      longitude: longitude,
      verificationRadiusM: verificationRadiusM ?? 50,
      version: (expectedVersion ?? 0) + 1,
      departments: departments,
    );
  }
}

class _FixedSessionRepository implements BranchSessionRepository {
  _FixedSessionRepository(this.snapshot);
  final BranchSessionSnapshot snapshot;

  @override
  Future<BranchSessionSnapshot> load(String companyId, String branchId) async =>
      snapshot;

  @override
  Future<BranchSessionSnapshot> control({
    required String companyId,
    required String branchId,
    required String action,
    bool? continuous,
    bool? requiresQr,
    bool? requiresLocation,
    DateTime? until,
  }) async => snapshot;

  @override
  Future<String> issueQr(String companyId, String branchId) async => '';

  @override
  Future<String> rotateQr(String companyId, String branchId) async => '';

  @override
  Future<String?> resolveBranchLink(Uri uri) async => null;
}

class _RadiusPunchRepository implements PunchRepository {
  _RadiusPunchRepository({this.prepareRadius, this.recordError});

  int? prepareRadius;
  AppFailure? recordError;
  int prepareCalls = 0;
  int recordCalls = 0;

  @override
  Future<PreparePunchResult> prepare({
    required String requestId,
    required String employeeCode,
    required String pin,
    required PunchAction action,
    String? branchToken,
  }) async {
    prepareCalls += 1;
    return PreparePunchResult(
      requestId: requestId,
      challenge: 'chal-$prepareCalls',
      requiresLocation: true,
      allowedRadiusM: prepareRadius,
    );
  }

  @override
  Future<PunchReceipt> record({
    required String requestId,
    required String challenge,
    String? branchToken,
    LocationReading? location,
  }) async {
    recordCalls += 1;
    if (recordError != null) {
      throw recordError!;
    }
    return PunchReceipt(
      requestId: requestId,
      punchId: 'p1',
      action: PunchAction.inn,
      occurredAt: DateTime.utc(2026, 12, 26, 9, 0),
      employeeCode: '000001',
      branchName: 'Branch 100',
    );
  }

  @override
  Future<PunchReceipt?> recover({
    required String requestId,
    required String employeeCode,
    required String pin,
    required PunchAction action,
  }) async => null;
}

class _StaticLocationGateway implements LocationGateway {
  @override
  Future<bool> ensurePermission() async => true;

  @override
  Future<LocationReading> readOnce() async => LocationReading(
    lat: 30.0448,
    lng: 31.2357,
    accuracyM: 5,
    measuredAt: DateTime.now().toUtc(),
  );
}

Widget _wrapRouter(Widget child, {Locale locale = const Locale('en')}) {
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => child),
      GoRoute(
        path: '/manager/:companyId/org',
        builder: (_, _) => const Scaffold(body: Text('ORG_LIST')),
      ),
      GoRoute(
        path: '/manager/:companyId',
        builder: (_, _) => const Scaffold(body: Text('MANAGER_HOME')),
      ),
      GoRoute(
        path: '/punch',
        builder: (_, _) => const Scaffold(body: Text('PUNCH_HOME')),
      ),
      GoRoute(
        path: '/punch/outside',
        builder: (_, _) => const OutsideRangePage(),
      ),
      GoRoute(
        path: '/punch/verifying',
        builder: (_, _) => const Scaffold(body: Text('VERIFYING')),
      ),
    ],
  );
  return MaterialApp.router(
    locale: locale,
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    routerConfig: router,
  );
}

void main() {
  group('parseVerificationRadius', () {
    test('accepts Western, Arabic-Indic, and Extended Arabic digits', () {
      expect(parseVerificationRadius('50').value, 50);
      expect(parseVerificationRadius('1').value, 1);
      expect(parseVerificationRadius('25').value, 25);
      expect(parseVerificationRadius('٢٥').value, 25);
      expect(parseVerificationRadius('١٠٠').value, 100);
      expect(parseVerificationRadius('۷۵').value, 75);
      expect(parseVerificationRadius('2147483647').value, 2147483647);
    });

    test(
      'rejects blank, zero, negative, fractions, nonnumeric, and overflow',
      () {
        expect(parseVerificationRadius('').error, RadiusValidationError.blank);
        expect(
          parseVerificationRadius('   ').error,
          RadiusValidationError.blank,
        );
        expect(
          parseVerificationRadius('0').error,
          RadiusValidationError.nonPositive,
        );
        expect(
          parseVerificationRadius('٠').error,
          RadiusValidationError.nonPositive,
        );
        expect(
          parseVerificationRadius('-10').error,
          RadiusValidationError.nonPositive,
        );
        expect(
          parseVerificationRadius('-٢٥').error,
          RadiusValidationError.nonPositive,
        );
        expect(
          parseVerificationRadius('25.5').error,
          RadiusValidationError.invalidFormat,
        );
        expect(
          parseVerificationRadius('50.0').error,
          RadiusValidationError.invalidFormat,
        );
        expect(
          parseVerificationRadius('٢٥٫٥').error,
          RadiusValidationError.invalidFormat,
        );
        expect(
          parseVerificationRadius('50m').error,
          RadiusValidationError.invalidFormat,
        );
        expect(
          parseVerificationRadius('abc').error,
          RadiusValidationError.invalidFormat,
        );
        expect(
          parseVerificationRadius('2147483648').error,
          RadiusValidationError.overflow,
        );
        expect(
          parseVerificationRadius('999999999999').error,
          RadiusValidationError.overflow,
        );
      },
    );
  });

  group('PunchErrorMapper allowed_radius_m', () {
    test(
      'extracts positive allowed_radius_m and never guesses 50 when absent',
      () {
        final withRadius = PunchErrorMapper.fromFunctionFailure(
          status: 400,
          details: {
            'error': 'location_outside',
            'distance_m': 40.0,
            'allowed_radius_m': 25,
          },
        );
        expect(withRadius.allowedRadiusM, 25);
        expect(withRadius.distanceM, 40.0);

        final withoutRadius = PunchErrorMapper.fromFunctionFailure(
          status: 400,
          details: {'error': 'location_outside', 'distance_m': 40.0},
        );
        expect(withoutRadius.allowedRadiusM, isNull);
      },
    );
  });

  group('EditBranchPage & CreateCompanyPage', () {
    testWidgets(
      'EditBranchPage pre-fills 50 for new branch, validates, accepts Arabic digits, and resets to 50',
      (tester) async {
        final repo = _RecordingOrgRepository();
        await tester.pumpWidget(
          RepositoryProvider<OrganizationRepository>.value(
            value: repo,
            child: _wrapRouter(
              const EditBranchPage(companyId: 'c1', branchId: 'new'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final radiusField = find.widgetWithText(TextField, '50');
        expect(radiusField, findsOneWidget);

        // Invalid zero blocks save
        await tester.enterText(radiusField, '0');
        await tester.tap(find.text('Save branch'));
        await tester.pumpAndSettle();
        expect(repo.saveCalls, 0);
        expect(find.textContaining('greater than zero'), findsOneWidget);

        // Reset to 50 button restores 50
        await tester.tap(find.text('Reset to 50m'));
        await tester.pumpAndSettle();
        expect(find.widgetWithText(TextField, '50'), findsOneWidget);

        // Arabic-Indic digits ٢٥ save as 25 without clamping
        await tester.enterText(find.widgetWithText(TextField, '50'), '٢٥');
        await tester.tap(find.text('Save branch'));
        await tester.pumpAndSettle();
        expect(repo.saveCalls, 1);
        expect(repo.lastSavedRadius, 25);
      },
    );

    testWidgets(
      'EditBranchPage loads saved radius/version and reloads on version_conflict',
      (tester) async {
        final repo = _RecordingOrgRepository(
          branchesByCompany: {
            'c1': const [
              BranchSummary(
                id: 'b1',
                name: 'Cairo HQ',
                latitude: 30.0444,
                longitude: 31.2357,
                verificationRadiusM: 75,
                version: 3,
              ),
            ],
          },
        )..failNextSaveWithConflict = true;

        await tester.pumpWidget(
          RepositoryProvider<OrganizationRepository>.value(
            value: repo,
            child: _wrapRouter(
              const EditBranchPage(companyId: 'c1', branchId: 'b1'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.widgetWithText(TextField, '75'), findsOneWidget);

        await tester.enterText(find.widgetWithText(TextField, '75'), '90');
        await tester.tap(find.text('Save branch'));
        await tester.pumpAndSettle();

        expect(repo.lastExpectedVersion, 3);
        expect(
          find.textContaining('changed in another session'),
          findsOneWidget,
        );
        expect(find.widgetWithText(TextField, '120'), findsOneWidget);
      },
    );

    testWidgets(
      'CreateCompanyPage pre-fills 50 for first branch and forwards parsed radius',
      (tester) async {
        final repo = _RecordingOrgRepository();
        final coordinator = CompanyFlowCoordinator();
        await tester.pumpWidget(
          MultiRepositoryProvider(
            providers: [
              RepositoryProvider<OrganizationRepository>.value(value: repo),
              RepositoryProvider<CompanyFlowCoordinator>.value(
                value: coordinator,
              ),
            ],
            child: _wrapRouter(const CreateCompanyPage()),
          ),
        );
        await tester.pumpAndSettle();

        final fields = find.byType(TextField);
        await tester.enterText(fields.at(0), 'Acme');
        await tester.enterText(fields.at(1), 'Main Branch');
        await tester.enterText(fields.at(2), '٣٠');
        await tester.tap(find.text('Save and start managing'));
        await tester.pumpAndSettle();

        expect(repo.lastFirstBranchRadius, 30);
      },
    );
  });

  group('CompaniesBranchesPage & BranchSessionPage radius display', () {
    testWidgets('displays dynamic per-branch radius instead of fixed 50', (
      tester,
    ) async {
      final orgRepo = _RecordingOrgRepository(
        branchesByCompany: {
          'c1': const [
            BranchSummary(
              id: 'b1',
              name: 'B25',
              verificationRadiusM: 25,
              employeeCount: 4,
            ),
            BranchSummary(
              id: 'b2',
              name: 'B100',
              verificationRadiusM: 100,
              employeeCount: 7,
            ),
          ],
        },
      );
      await tester.pumpWidget(
        RepositoryProvider<OrganizationRepository>.value(
          value: orgRepo,
          child: _wrapRouter(const CompaniesBranchesPage(companyId: 'c1')),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('25 m • 4'), findsOneWidget);
      expect(find.text('100 m • 7'), findsOneWidget);

      final sessRepo = _FixedSessionRepository(
        const BranchSessionSnapshot(
          branchId: 'b1',
          branchName: 'B25',
          state: BranchSessionState.active,
          continuous: true,
          requiresQr: false,
          requiresLocation: true,
          verificationRadiusM: 25,
        ),
      );
      await tester.pumpWidget(
        RepositoryProvider<BranchSessionRepository>.value(
          value: sessRepo,
          child: _wrapRouter(
            const BranchSessionPage(companyId: 'c1', branchId: 'b1'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Verification radius: 25m'), findsOneWidget);
    });
  });

  group('PunchBloc, VerifyLocationPage, and OutsideRangePage (S03)', () {
    testWidgets(
      'S03 displays actual server allowedRadiusM in EN and AR and never guesses 50 when unavailable',
      (tester) async {
        final bloc = PunchBloc(
          repository: _RadiusPunchRepository(),
          locationGateway: _StaticLocationGateway(),
        );
        addTearDown(bloc.close);

        // English with explicit 25m radius and 40.00m distance
        await tester.pumpWidget(
          BlocProvider<PunchBloc>.value(
            value: bloc,
            child: MaterialApp(
              locale: const Locale('en'),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              home: const OutsideRangePage(
                distanceM: 40.0,
                allowedRadiusM: 25,
                branchName: 'HQ',
              ),
            ),
          ),
        );
        await tester.pump();
        expect(find.text('40.00 m'), findsOneWidget);
        expect(find.text('25 m'), findsOneWidget);
        expect(find.text('50 m'), findsNothing);

        // Arabic with unavailable radius -> localized fallback, NOT 50
        await tester.pumpWidget(
          BlocProvider<PunchBloc>.value(
            value: bloc,
            child: MaterialApp(
              locale: const Locale('ar'),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              home: const OutsideRangePage(distanceM: 40.0),
            ),
          ),
        );
        await tester.pump();
        expect(find.text('نطاق التحقق غير متاح'), findsOneWidget);
        expect(find.text('50 م'), findsNothing);
      },
    );

    test(
      'policy_changed clears stale challenge, updates effective radius, and never auto-submits',
      () async {
        final repo = _RadiusPunchRepository(
          prepareRadius: 25,
          recordError: const AppFailure(
            FailureKind.validation,
            'policy_changed',
            code: 'policy_changed',
            allowedRadiusM: 100,
          ),
        );
        final bloc = PunchBloc(
          repository: repo,
          locationGateway: _StaticLocationGateway(),
        );

        bloc.add(PunchSubmitted(employeeCode: '000001', pin: '123456'));
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(bloc.state.phase, PunchPhase.needLocation);
        expect(bloc.state.allowedRadiusM, 25);

        bloc.add(PunchLocationConfirmed());
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(bloc.state.phase, PunchPhase.error);
        expect(bloc.state.message, 'policy_changed');
        expect(bloc.state.allowedRadiusM, 100);
        expect(bloc.state.challenge, isNull);
        expect(bloc.state.location, isNull);
        expect(repo.prepareCalls, 1);
        expect(repo.recordCalls, 1);

        await bloc.close();
      },
    );

    testWidgets(
      'VerifyLocationPage shows fallback when allowedRadiusM is null instead of 50',
      (tester) async {
        final repo = _RadiusPunchRepository(
          prepareRadius: null,
          recordError: const AppFailure(
            FailureKind.validation,
            'location_stale',
            code: 'location_stale',
          ),
        );
        final bloc = PunchBloc(
          repository: repo,
          locationGateway: _StaticLocationGateway(),
        );
        addTearDown(bloc.close);
        await tester.pumpWidget(
          BlocProvider<PunchBloc>.value(
            value: bloc,
            child: _wrapRouter(const VerifyLocationPage()),
          ),
        );
        await tester.pump();
        expect(find.text('Allowed radius unavailable'), findsOneWidget);
        expect(find.text('50 m'), findsNothing);
      },
    );
  });
}
