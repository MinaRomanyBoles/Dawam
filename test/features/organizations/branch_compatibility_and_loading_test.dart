import 'dart:async';

import 'package:dawam/app/company_flow_coordinator.dart';
import 'package:dawam/core/config/app_config.dart';
import 'package:dawam/core/l10n/app_localizations.dart';
import 'package:dawam/core/network/app_failure.dart';
import 'package:dawam/core/network/rpc_client.dart';
import 'package:dawam/core/network/supabase_gateway.dart';
import 'package:dawam/features/organizations/data/supabase_organization_repository.dart';
import 'package:dawam/features/organizations/domain/org_models.dart';
import 'package:dawam/features/organizations/domain/organization_repository.dart';
import 'package:dawam/features/organizations/presentation/pages/create_company_page.dart';
import 'package:dawam/features/organizations/presentation/pages/edit_branch_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

class _FakeRpcClient extends RpcClient {
  _FakeRpcClient()
    : super(
        SupabaseGateway(
          const AppConfig(
            supabaseUrl: 'https://example.invalid',
            supabaseAnonKey: 'test-anon-key',
          ),
        ),
      );

  bool failProbeLegacy42703 = false;
  int probeCalls = 0;
  final List<Map<String, dynamic>> rpcCalls = [];
  Map<String, dynamic> Function(String name, Map<String, dynamic>? params)?
  onRpc;
  List<Map<String, dynamic>> branchRows = const [];

  @override
  Future<void> probeColumn(String table, String column) async {
    probeCalls += 1;
    if (failProbeLegacy42703) {
      throw const AppFailure(
        FailureKind.server,
        'PostgrestException(message: column branches.verification_radius_m does not exist, code: 42703)',
        code: '42703',
      );
    }
  }

  @override
  Future<dynamic> rpc(String name, [Map<String, dynamic>? params]) async {
    rpcCalls.add({'name': name, 'params': params});
    if (onRpc != null) {
      return onRpc!(name, params);
    }
    return {'id': 'generated-id', 'version': 1, 'verification_radius_m': 50};
  }

  @override
  Future<List<Map<String, dynamic>>> select(
    String table, {
    String? companyId,
    String columns = '*',
  }) async {
    if (table == 'branches') {
      return branchRows;
    }
    return const [];
  }
}

class _ControllableOrgRepository implements OrganizationRepository {
  final List<Completer<List<BranchSummary>>> loadCompleters = [];
  final List<String> requestedCompanies = [];
  bool failNextCreateWithUpgrade = false;
  int saveCalls = 0;
  int? lastSavedRadius;
  int? lastExpectedVersion;

  @override
  Future<List<CompanySummary>> listCompanies() async => const [];

  @override
  Future<CompanySummary> createCompany({
    required String name,
    String? firstBranch,
    int? firstBranchRadiusM,
    String? department,
  }) async {
    if (failNextCreateWithUpgrade) {
      throw const AppFailure(
        FailureKind.config,
        'backend_upgrade_required',
        code: 'backend_upgrade_required',
      );
    }
    return CompanySummary(id: 'c1', name: name, branchCount: 1);
  }

  @override
  Future<List<BranchSummary>> listBranches(String companyId) {
    requestedCompanies.add(companyId);
    final completer = Completer<List<BranchSummary>>();
    loadCompleters.add(completer);
    return completer.future;
  }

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
  group('SupabaseOrganizationRepository 030/031 vs 032/033 compatibility', () {
    test(
      'blocks createCompany(firstBranch), createBranch, and updateBranch BEFORE mutating data on 030/031 backends',
      () async {
        final rpc = _FakeRpcClient()..failProbeLegacy42703 = true;
        final repo = SupabaseOrganizationRepository(rpc.gateway, rpc: rpc);

        await expectLater(
          () => repo.createCompany(
            name: 'Legacy Co',
            firstBranch: 'HQ',
            firstBranchRadiusM: 80,
          ),
          throwsA(
            isA<AppFailure>().having(
              (f) => f.code,
              'code',
              'backend_upgrade_required',
            ),
          ),
        );

        await expectLater(
          () => repo.saveBranch(
            companyId: 'c1',
            name: 'New Branch',
            verificationRadiusM: 80,
          ),
          throwsA(
            isA<AppFailure>().having(
              (f) => f.code,
              'code',
              'backend_upgrade_required',
            ),
          ),
        );

        await expectLater(
          () => repo.saveBranch(
            companyId: 'c1',
            branchId: 'b1',
            name: 'Existing Branch',
            verificationRadiusM: 80,
            expectedVersion: 1,
          ),
          throwsA(
            isA<AppFailure>().having(
              (f) => f.code,
              'code',
              'backend_upgrade_required',
            ),
          ),
        );

        // Capability check stopped all three BEFORE calling manage_organization.
        expect(rpc.probeCalls, 3);
        expect(rpc.rpcCalls, isEmpty);
      },
    );

    test(
      'never substitutes requested radius when server omits or mismatches verification_radius_m',
      () async {
        final rpc = _FakeRpcClient()
          ..onRpc = (name, params) {
            final level = params?['p_level'];
            if (level == 'company') {
              return {'id': 'c-new', 'version': 1};
            }
            // Simulate legacy manage_organization returning only {id, version}
            return {'id': 'b1', 'version': 2};
          };
        final repo = SupabaseOrganizationRepository(rpc.gateway, rpc: rpc);

        await expectLater(
          () => repo.createCompany(
            name: 'Co',
            firstBranch: 'First',
            firstBranchRadiusM: 75,
          ),
          throwsA(
            isA<AppFailure>().having(
              (f) => f.code,
              'code',
              'backend_upgrade_required',
            ),
          ),
        );

        await expectLater(
          () => repo.saveBranch(
            companyId: 'c1',
            branchId: 'b1',
            name: 'HQ',
            verificationRadiusM: 75,
            expectedVersion: 1,
          ),
          throwsA(
            isA<AppFailure>().having(
              (f) => f.code,
              'code',
              'backend_upgrade_required',
            ),
          ),
        );

        // Mismatched response (requested 120, server echoed 50) also fails loudly.
        rpc.onRpc = (_, _) => {
          'id': 'b1',
          'version': 2,
          'verification_radius_m': 50,
        };
        await expectLater(
          () => repo.saveBranch(
            companyId: 'c1',
            branchId: 'b1',
            name: 'HQ',
            verificationRadiusM: 120,
            expectedVersion: 1,
          ),
          throwsA(
            isA<AppFailure>().having(
              (f) => f.code,
              'code',
              'backend_upgrade_required',
            ),
          ),
        );
      },
    );

    test(
      'rejects existing-branch radius update with absent expectedVersion before RPC and rejects legacy listBranches rows',
      () async {
        final rpc = _FakeRpcClient()
          ..branchRows = [
            {
              'id': 'b1',
              'company_id': 'c1',
              'name': 'Legacy Row',
              'version': 1,
            },
          ];
        final repo = SupabaseOrganizationRepository(rpc.gateway, rpc: rpc);

        await expectLater(
          () => repo.saveBranch(
            companyId: 'c1',
            branchId: 'b1',
            name: 'HQ',
            verificationRadiusM: 50,
            expectedVersion: null,
          ),
          throwsA(
            isA<AppFailure>().having((f) => f.code, 'code', 'version_required'),
          ),
        );
        expect(rpc.rpcCalls, isEmpty);

        await expectLater(
          () => repo.listBranches('c1'),
          throwsA(
            isA<AppFailure>().having(
              (f) => f.code,
              'code',
              'backend_upgrade_required',
            ),
          ),
        );
      },
    );

    test(
      'accepts authoritative 032/033 response and reflects persisted value on refetch',
      () async {
        final rpc = _FakeRpcClient()
          ..onRpc = (_, params) {
            return {'id': 'b1', 'version': 4, 'verification_radius_m': 135};
          }
          ..branchRows = [
            {
              'id': 'b1',
              'company_id': 'c1',
              'name': 'HQ',
              'verification_radius_m': 135,
              'version': 4,
            },
          ];
        final repo = SupabaseOrganizationRepository(rpc.gateway, rpc: rpc);

        final saved = await repo.saveBranch(
          companyId: 'c1',
          branchId: 'b1',
          name: 'HQ',
          verificationRadiusM: 135,
          expectedVersion: 3,
        );
        expect(saved.verificationRadiusM, 135);
        expect(saved.version, 4);

        final refetched = await repo.listBranches('c1');
        expect(refetched.single.verificationRadiusM, 135);
        expect(refetched.single.version, 4);
      },
    );
  });

  group('EditBranchPage loading, retry, switching & version guard', () {
    testWidgets(
      'disables editing and saving while loading an existing branch, then enables with loaded radius and version',
      (tester) async {
        final repo = _ControllableOrgRepository();
        await tester.pumpWidget(
          RepositoryProvider<OrganizationRepository>.value(
            value: repo,
            child: _wrapRouter(
              const EditBranchPage(companyId: 'c1', branchId: 'b1'),
            ),
          ),
        );
        await tester.pump();

        // While loading: progress bar visible, inputs disabled, Save disabled, never defaults to 50.
        expect(find.byType(LinearProgressIndicator), findsOneWidget);
        expect(find.widgetWithText(TextField, '50'), findsNothing);
        final fields = tester.widgetList<TextField>(find.byType(TextField));
        for (final field in fields) {
          expect(field.enabled, isFalse);
        }
        await tester.tap(find.text('Save branch'));
        await tester.pump();
        expect(repo.saveCalls, 0);

        // Complete load with saved 140m and version 5
        repo.loadCompleters.single.complete(const [
          BranchSummary(
            id: 'b1',
            name: 'Alexandria',
            latitude: 31.2001,
            longitude: 29.9187,
            verificationRadiusM: 140,
            version: 5,
          ),
        ]);
        await tester.pumpAndSettle();

        expect(find.byType(LinearProgressIndicator), findsNothing);
        expect(find.widgetWithText(TextField, '140'), findsOneWidget);
        await tester.tap(find.text('Save branch'));
        await tester.pumpAndSettle();
        expect(repo.saveCalls, 1);
        expect(repo.lastSavedRadius, 140);
        expect(repo.lastExpectedVersion, 5);
      },
    );

    testWidgets(
      'handles failed and missing loads with disabled editing and Retry recovery',
      (tester) async {
        final repo = _ControllableOrgRepository();
        await tester.pumpWidget(
          RepositoryProvider<OrganizationRepository>.value(
            value: repo,
            child: _wrapRouter(
              const EditBranchPage(companyId: 'c1', branchId: 'b1'),
            ),
          ),
        );
        await tester.pump();

        // First load fails
        repo.loadCompleters[0].completeError(
          const AppFailure(FailureKind.network, 'timeout'),
        );
        await tester.pumpAndSettle();

        expect(
          find.textContaining('Could not load the current branch details'),
          findsOneWidget,
        );
        expect(find.text('Try again'), findsOneWidget);
        await tester.tap(find.text('Save branch'));
        await tester.pump();
        expect(repo.saveCalls, 0);

        // Retry returns list missing b1
        await tester.tap(find.text('Try again'));
        await tester.pump();
        repo.loadCompleters[1].complete(const [
          BranchSummary(id: 'other', name: 'Other', verificationRadiusM: 60),
        ]);
        await tester.pumpAndSettle();
        expect(find.text('Try again'), findsOneWidget);
        expect(repo.saveCalls, 0);

        // Second retry succeeds with b1
        await tester.tap(find.text('Try again'));
        await tester.pump();
        repo.loadCompleters[2].complete(const [
          BranchSummary(
            id: 'b1',
            name: 'Recovered Branch',
            verificationRadiusM: 85,
            version: 7,
          ),
        ]);
        await tester.pumpAndSettle();
        expect(find.widgetWithText(TextField, '85'), findsOneWidget);
        expect(find.text('Try again'), findsNothing);
      },
    );

    testWidgets(
      'switching branchId/companyId resets stale fields and ignores obsolete async response',
      (tester) async {
        final repo = _ControllableOrgRepository();
        final target = ValueNotifier<({String companyId, String branchId})>((
          companyId: 'c1',
          branchId: 'b1',
        ));
        addTearDown(target.dispose);

        await tester.pumpWidget(
          RepositoryProvider<OrganizationRepository>.value(
            value: repo,
            child: _wrapRouter(
              ValueListenableBuilder(
                valueListenable: target,
                builder: (_, value, _) => EditBranchPage(
                  companyId: value.companyId,
                  branchId: value.branchId,
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(repo.loadCompleters.length, 1);

        // Switch to company c2, branch b2 BEFORE c1/b1 resolves
        target.value = (companyId: 'c2', branchId: 'b2');
        await tester.pump();
        expect(repo.loadCompleters.length, 2);

        // Resolve new target (c2/b2) first
        repo.loadCompleters[1].complete(const [
          BranchSummary(
            id: 'b2',
            name: 'Company 2 Branch',
            verificationRadiusM: 25,
            version: 9,
          ),
        ]);
        await tester.pumpAndSettle();
        expect(
          find.widgetWithText(TextField, 'Company 2 Branch'),
          findsOneWidget,
        );
        expect(find.widgetWithText(TextField, '25'), findsOneWidget);

        // Now resolve obsolete c1/b1 late — must be completely ignored!
        repo.loadCompleters[0].complete(const [
          BranchSummary(
            id: 'b1',
            name: 'Obsolete Branch',
            verificationRadiusM: 999,
            version: 1,
          ),
        ]);
        await tester.pumpAndSettle();

        expect(
          find.widgetWithText(TextField, 'Company 2 Branch'),
          findsOneWidget,
        );
        expect(find.widgetWithText(TextField, '25'), findsOneWidget);
        expect(find.widgetWithText(TextField, '999'), findsNothing);

        await tester.tap(find.text('Save branch'));
        await tester.pumpAndSettle();
        expect(repo.lastSavedRadius, 25);
        expect(repo.lastExpectedVersion, 9);
      },
    );

    testWidgets(
      'CreateCompanyPage displays localized upgrade error when backend lacks 032/033',
      (tester) async {
        final repo = _ControllableOrgRepository()
          ..failNextCreateWithUpgrade = true;
        final coordinator = CompanyFlowCoordinator();

        await tester.pumpWidget(
          MultiRepositoryProvider(
            providers: [
              RepositoryProvider<OrganizationRepository>.value(value: repo),
              RepositoryProvider<CompanyFlowCoordinator>.value(
                value: coordinator,
              ),
            ],
            child: _wrapRouter(
              const CreateCompanyPage(),
              locale: const Locale('ar'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final fields = find.byType(TextField);
        await tester.enterText(fields.at(0), 'شركة تجريبية');
        await tester.enterText(fields.at(1), 'الفرع الرئيسي');
        await tester.enterText(fields.at(2), '١٢٠');
        await tester.tap(find.text('حفظ وبدء الإدارة'));
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.textContaining('يتطلب الخادم الترقية'),
          150,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.textContaining('يتطلب الخادم الترقية'), findsOneWidget);
        expect(find.text('MANAGER_HOME'), findsNothing);
      },
    );
  });
}
