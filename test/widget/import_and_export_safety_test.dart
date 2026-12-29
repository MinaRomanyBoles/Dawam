import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dawam/app/app.dart';
import 'package:dawam/app/company_flow_coordinator.dart';
import 'package:dawam/features/auth/domain/session_models.dart';
import 'package:dawam/features/employees/domain/employee_models.dart';
import 'package:dawam/features/employees/presentation/pages/import_employees_page.dart';
import 'package:dawam/features/reports/domain/report_models.dart';
import 'package:dawam/features/reports/presentation/pages/report_results_page.dart';
import 'package:dawam/features/reports/presentation/pages/reports_page.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../support/fakes.dart';

class _QueueFilePicker extends FilePicker {
  final List<Future<FilePickerResult?> Function()> pickHandlers = [];
  final List<Future<String?> Function(Uint8List? bytes)> saveHandlers = [];
  Uint8List? lastSavedBytes;

  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = true,
    int compressionQuality = 30,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async {
    return pickHandlers.removeAt(0)();
  }

  @override
  Future<String?> saveFile({
    String? dialogTitle,
    String? fileName,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Uint8List? bytes,
    bool lockParentWindow = false,
  }) async {
    lastSavedBytes = bytes;
    return saveHandlers.removeAt(0)(bytes);
  }
}

class _ScriptedEmployeeRepo extends EmptyEmployeeRepository {
  final List<Future<ImportPreview> Function(String fileName)> previewHandlers =
      [];
  final List<String> committedIds = [];
  Completer<void>? commitGate;

  @override
  Future<ImportPreview> previewImport({
    required String companyId,
    required String fileName,
    required List<int> bytes,
    String? defaultBranchId,
  }) {
    return previewHandlers.removeAt(0)(fileName);
  }

  @override
  Future<List<ImportedEmployee>> commitImport({
    required String companyId,
    required String previewId,
    String? defaultBranchId,
  }) async {
    committedIds.add(previewId);
    if (commitGate != null) {
      await commitGate!.future;
    }
    return const [];
  }
}

class _ScriptedReportRepo extends EmptyReportRepository {
  final Map<String, ReportRun?> lastByKind = {};
  final Map<String, Completer<ReportRun>> refreshCompleters = {};
  ReportFilters? lastExportFilters;
  String? lastExportRunId;
  Object? exportError;
  String csvBody = 'employee_code,name\n000001,نادية\n';

  @override
  Future<ReportRun?> readLast(String companyId, ReportFilters filters) async {
    return lastByKind[filters.kind];
  }

  @override
  Future<ReportRun?> readRun(
    String companyId,
    String runId,
    ReportFilters filters,
  ) async {
    return lastByKind[filters.kind] ?? last;
  }

  @override
  Future<ReportRun> refresh(String companyId, ReportFilters filters) {
    final completer = refreshCompleters[filters.kind];
    if (completer != null) {
      return completer.future;
    }
    return super.refresh(companyId, filters);
  }

  @override
  Future<String> exportCsv(
    String companyId,
    String runId, {
    ReportFilters? filters,
  }) async {
    lastExportRunId = runId;
    lastExportFilters = filters;
    if (exportError != null) {
      throw exportError!;
    }
    return csvBody;
  }
}

void main() {
  Future<GoRouter> openManager(
    WidgetTester tester, {
    required String route,
    _ScriptedEmployeeRepo? employees,
    _ScriptedReportRepo? reports,
    CompanyFlowCoordinator? coordinator,
  }) async {
    final auth = FakeAuthRepository()
      ..user = const ManagerIdentity(
        userId: 'u1',
        email: 'manager@example.test',
        emailConfirmed: true,
      );
    await tester.pumpWidget(
      DawamApp(
        dependencies: fakeDependencies(
          auth: auth,
          employeeRepository: employees,
          reportRepository: reports,
          coordinator: coordinator,
        ),
        locale: const Locale('en'),
      ),
    );
    await tester.pumpAndSettle();
    await unlockRestoredManager(tester);
    final router = GoRouter.of(tester.element(find.byType(Navigator)));
    router.go(route);
    await tester.pumpAndSettle();
    return router;
  }

  testWidgets(
    '3E Import: selecting File B clears File A preview so A can never commit when B fails or times out',
    (tester) async {
      final picker = _QueueFilePicker();
      FilePicker.platform = picker;
      final employees = _ScriptedEmployeeRepo();

      picker.pickHandlers.addAll([
        () async => FilePickerResult([
          PlatformFile(
            name: 'fileA.csv',
            size: 16,
            bytes: Uint8List.fromList(utf8.encode('name\nNadia\n')),
          ),
        ]),
        () async => FilePickerResult([
          PlatformFile(
            name: 'fileB.csv',
            size: 16,
            bytes: Uint8List.fromList(utf8.encode('name\nBroken\n')),
          ),
        ]),
      ]);

      employees.previewHandlers.addAll([
        (name) async => ImportPreview(
          previewId: 'preview-A',
          fileName: name,
          validRows: 1,
          errors: const [],
        ),
        (_) async => throw TimeoutException('preview timeout'),
      ]);

      await openManager(
        tester,
        route: '/manager/c1/employees/import',
        employees: employees,
      );
      expect(find.byType(ImportEmployeesPage), findsOneWidget);

      // Step 1: Preview File A -> confirm is enabled.
      await tester.tap(find.text('Choose Excel or CSV file'));
      await tester.pumpAndSettle();
      expect(find.text('Selected file: fileA.csv'), findsOneWidget);
      expect(find.text('Valid rows: 1'), findsOneWidget);

      // Step 2: Select File B whose preview times out -> File A preview MUST be cleared!
      await tester.tap(find.text('Choose Excel or CSV file'));
      await tester.pumpAndSettle();

      expect(find.text('Valid rows: 1'), findsNothing);
      expect(
        find.text(
          'Could not validate this file. Fix or re-select the file before importing.',
        ),
        findsOneWidget,
      );
      // Confirm button must be disabled; tapping it cannot commit preview-A.
      await tester.tap(find.text('Confirm import'));
      await tester.pumpAndSettle();
      expect(employees.committedIds, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    '3E Import: guards duplicate confirm and ignores preview after company switch',
    (tester) async {
      final picker = _QueueFilePicker();
      FilePicker.platform = picker;
      final employees = _ScriptedEmployeeRepo();
      final coordinator = CompanyFlowCoordinator()..selectCompany('c1');
      final slowPreview = Completer<ImportPreview>();
      final commitGate = Completer<void>();

      picker.pickHandlers.addAll([
        () async => FilePickerResult([
          PlatformFile(
            name: 'good.csv',
            size: 16,
            bytes: Uint8List.fromList(utf8.encode('name\nSara\n')),
          ),
        ]),
        () async => FilePickerResult([
          PlatformFile(
            name: 'switched.csv',
            size: 16,
            bytes: Uint8List.fromList(utf8.encode('name\nAli\n')),
          ),
        ]),
      ]);

      employees.previewHandlers.addAll([
        (name) async => ImportPreview(
          previewId: 'preview-good',
          fileName: name,
          validRows: 1,
          errors: const [],
        ),
        (_) => slowPreview.future,
      ]);

      await openManager(
        tester,
        route: '/manager/c1/employees/import',
        employees: employees,
        coordinator: coordinator,
      );

      // Preview slow file then switch company before it resolves -> ignored.
      picker.pickHandlers.insert(0, picker.pickHandlers.removeAt(1));
      employees.previewHandlers.insert(
        0,
        employees.previewHandlers.removeAt(1),
      );
      await tester.tap(find.text('Choose Excel or CSV file'));
      await tester.pump();
      coordinator.selectCompany('c2');
      slowPreview.complete(
        const ImportPreview(
          previewId: 'preview-wrong-co',
          fileName: 'switched.csv',
          validRows: 1,
          errors: [],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Valid rows: 1'), findsNothing);

      // Switch back to c1, preview good file, double-tap Confirm -> single commit call.
      coordinator.selectCompany('c1');
      employees.commitGate = commitGate;
      await tester.tap(find.text('Choose Excel or CSV file'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm import'));
      await tester.pump();
      await tester.tap(find.text('Confirm import'));
      await tester.pump();
      expect(employees.committedIds, ['preview-good']);
      commitGate.complete();
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    '3E Export: clears prior CSV saved banner on subsequent failure and preserves Arabic UTF-8 + run filters',
    (tester) async {
      final picker = _QueueFilePicker();
      FilePicker.platform = picker;
      final reports = _ScriptedReportRepo()
        ..last = ReportRun(
          id: 'run-arabic-1',
          calculatedAt: DateTime.utc(2026, 12, 26, 8),
          stale: false,
          filters: const {
            'branch_id': 'b-cairo',
            'from': '2026-12-01',
            'to': '2026-12-26',
          },
          rows: const [
            ReportRow(
              employeeName: 'نادية',
              employeeCode: '000001',
              recorded: '08:00',
              late: '00:00',
              gaps: '00:00',
              shortfall: '00:00',
              overtime: '00:00',
            ),
          ],
        );

      picker.saveHandlers.addAll([
        (_) async => '/tmp/dawam-report.csv',
        (_) async => throw StateError('disk full'),
      ]);

      await openManager(
        tester,
        route: '/manager/c1/reports/result?runId=run-arabic-1&kind=summary',
        reports: reports,
      );
      expect(find.byType(ReportResultsPage), findsOneWidget);

      // Export 1 succeeds with stored run filters and Arabic UTF-8 bytes.
      await tester.tap(find.text('Save CSV'));
      await tester.pumpAndSettle();
      expect(find.text('CSV saved.'), findsOneWidget);
      expect(reports.lastExportRunId, 'run-arabic-1');
      expect(reports.lastExportFilters?.branchId, 'b-cairo');
      expect(reports.lastExportFilters?.from, '2026-12-01');
      expect(utf8.decode(picker.lastSavedBytes!), contains('نادية'));

      // Export 2 fails -> prior "CSV saved." MUST be cleared, clean error shown, no crash.
      await tester.tap(find.text('Save CSV'));
      await tester.pumpAndSettle();
      expect(find.text('CSV saved.'), findsNothing);
      expect(find.text('Could not export CSV. Try again.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'T28 ReportsPage: switching report kind while earlier refresh is in flight ignores stale run_id',
    (tester) async {
      final summaryRefresh = Completer<ReportRun>();
      final reports = _ScriptedReportRepo()
        ..lastByKind['summary'] = ReportRun(
          id: 'run-summary-old',
          calculatedAt: DateTime.utc(2026, 12, 26, 7),
          stale: false,
          rows: const [],
        )
        ..lastByKind['daily'] = ReportRun(
          id: 'run-daily-1',
          calculatedAt: DateTime.utc(2026, 12, 26, 8),
          stale: false,
          filters: const {'from': '2026-12-01', 'to': '2026-12-26'},
          rows: const [],
        )
        ..lastByKind['movements'] = ReportRun(
          id: 'run-movements-1',
          calculatedAt: DateTime.utc(2026, 12, 26, 8, 30),
          stale: false,
          rows: const [],
        )
        ..refreshCompleters['summary'] = summaryRefresh;

      final router = await openManager(
        tester,
        route: '/manager/c1/reports',
        reports: reports,
      );
      expect(find.byType(ReportsPage), findsOneWidget);

      // Start a slow refresh on Summary.
      await tester.tap(find.text('Refresh report'));
      await tester.pump();

      // Switch to Daily while Summary refresh is still in flight.
      await tester.tap(find.text('Daily'));
      await tester.pumpAndSettle();

      // Now the stale Summary refresh completes late -> MUST be ignored and NOT navigate with kind=daily!
      summaryRefresh.complete(
        ReportRun(
          id: 'run-summary-stale',
          calculatedAt: DateTime.utc(2026, 12, 26, 9),
          stale: false,
          rows: const [],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(ReportsPage), findsOneWidget);
      expect(find.byType(ReportResultsPage), findsNothing);
      expect(
        router.routerDelegate.currentConfiguration.uri.path,
        '/manager/c1/reports',
      );

      // Opening Report results from Daily uses run-daily-1 with kind=daily (never run-summary-stale).
      await tester.scrollUntilVisible(
        find.text('Report results'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Report results'));
      await tester.pumpAndSettle();
      final uri = router.routerDelegate.currentConfiguration.uri;
      expect(uri.path, '/manager/c1/reports/result');
      expect(uri.queryParameters['runId'], 'run-daily-1');
      expect(uri.queryParameters['kind'], 'daily');

      // Also verify Movements report tab separately.
      router.go('/manager/c1/reports');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Movements'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Report results'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Report results'));
      await tester.pumpAndSettle();
      final movUri = router.routerDelegate.currentConfiguration.uri;
      expect(movUri.queryParameters['runId'], 'run-movements-1');
      expect(movUri.queryParameters['kind'], 'movements');
    },
  );
}
