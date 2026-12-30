import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dawam/app/app.dart';
import 'package:dawam/features/auth/domain/session_models.dart';
import 'package:dawam/features/employees/domain/employee_models.dart';
import 'package:dawam/features/employees/presentation/pages/import_employees_page.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../support/fakes.dart';

class _QueueFilePicker extends FilePicker {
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
    return FilePickerResult([
      PlatformFile(
        name: 'staff.csv',
        size: 16,
        bytes: Uint8List.fromList(utf8.encode('name\nNadia\nOmar\n')),
      ),
    ]);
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
  }) async => null;
}

class _DelayedPinRepository extends EmptyEmployeeRepository {
  final Map<String, Completer<String>> pins = {
    'e1': Completer<String>(),
    'e2': Completer<String>(),
  };
  final List<String> requested = [];

  @override
  Future<ImportPreview> previewImport({
    required String companyId,
    required String fileName,
    required List<int> bytes,
    String? defaultBranchId,
  }) async {
    return ImportPreview(
      previewId: 'p1',
      fileName: fileName,
      validRows: 2,
      errors: const [],
    );
  }

  @override
  Future<List<ImportedEmployee>> commitImport({
    required String companyId,
    required String previewId,
    String? defaultBranchId,
  }) async {
    return const [
      ImportedEmployee(id: 'e1', code: '000001', name: 'Nadia'),
      ImportedEmployee(id: 'e2', code: '000002', name: 'Omar'),
    ];
  }

  @override
  Future<String> resetPin(String companyId, String employeeId) {
    requested.add(employeeId);
    return pins[employeeId]!.future;
  }
}

void main() {
  testWidgets(
    'delayed reversed PIN responses stay bound to the requested employee',
    (tester) async {
      FilePicker.platform = _QueueFilePicker();
      final employees = _DelayedPinRepository();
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
          ),
          locale: const Locale('en'),
        ),
      );
      await tester.pumpAndSettle();
      await unlockRestoredManager(tester);
      GoRouter.of(
        tester.element(find.byType(Navigator)),
      ).go('/manager/c1/employees/import');
      await tester.pumpAndSettle();
      expect(find.byType(ImportEmployeesPage), findsOneWidget);

      await tester.tap(find.text('Choose Excel or CSV file'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm import'));
      await tester.pumpAndSettle();
      expect(find.text('Nadia'), findsOneWidget);
      expect(find.text('Omar'), findsOneWidget);

      await tester.tap(find.text('Set up PIN').first);
      await tester.pump();
      await tester.tap(find.text('Set up PIN').last);
      await tester.pump();
      expect(employees.requested, ['e1', 'e2']);

      employees.pins['e2']!.complete('222222');
      await tester.pump();
      expect(find.text('222222'), findsOneWidget);
      expect(find.text('PIN for Omar (000002)'), findsOneWidget);
      expect(find.text('111111'), findsNothing);

      employees.pins['e1']!.complete('111111');
      await tester.pump();
      expect(find.text('111111'), findsNothing);
      expect(find.text('222222'), findsOneWidget);
      expect(find.text('PIN for Omar (000002)'), findsOneWidget);
      expect(find.text('PIN for Nadia (000001)'), findsNothing);

      await tester.tap(find.text('Done').first);
      await tester.pump();
      expect(find.text('222222'), findsNothing);
    },
  );

  testWidgets('repeated PIN request for the same employee is ignored', (
    tester,
  ) async {
    FilePicker.platform = _QueueFilePicker();
    final employees = _DelayedPinRepository();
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
        ),
        locale: const Locale('en'),
      ),
    );
    await tester.pumpAndSettle();
    await unlockRestoredManager(tester);
    GoRouter.of(
      tester.element(find.byType(Navigator)),
    ).go('/manager/c1/employees/import');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose Excel or CSV file'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm import'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Set up PIN').first);
    await tester.pump();
    await tester.tap(find.text('Set up PIN').first);
    await tester.pump();
    expect(employees.requested, ['e1']);
    employees.pins['e1']!.complete('111111');
    await tester.pump();
    expect(find.text('PIN for Nadia (000001)'), findsOneWidget);
  });

  testWidgets('late PIN after leaving the import page is discarded', (
    tester,
  ) async {
    FilePicker.platform = _QueueFilePicker();
    final employees = _DelayedPinRepository();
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
        ),
        locale: const Locale('en'),
      ),
    );
    await tester.pumpAndSettle();
    await unlockRestoredManager(tester);
    GoRouter.of(
      tester.element(find.byType(Navigator)),
    ).go('/manager/c1/employees/import');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose Excel or CSV file'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm import'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Set up PIN').first);
    await tester.pump();
    GoRouter.of(
      tester.element(find.byType(Navigator)),
    ).go('/manager/c1/employees');
    await tester.pumpAndSettle();
    employees.pins['e1']!.complete('111111');
    await tester.pump();
    expect(find.text('111111'), findsNothing);
    expect(find.text('PIN for Nadia (000001)'), findsNothing);
  });

  testWidgets('late PIN after backgrounding is discarded', (tester) async {
    FilePicker.platform = _QueueFilePicker();
    final employees = _DelayedPinRepository();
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
        ),
        locale: const Locale('en'),
      ),
    );
    await tester.pumpAndSettle();
    await unlockRestoredManager(tester);
    GoRouter.of(
      tester.element(find.byType(Navigator)),
    ).go('/manager/c1/employees/import');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose Excel or CSV file'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm import'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Set up PIN').first);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    employees.pins['e1']!.complete('111111');
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(find.text('111111'), findsNothing);
    expect(find.text('PIN for Nadia (000001)'), findsNothing);
  });
}
