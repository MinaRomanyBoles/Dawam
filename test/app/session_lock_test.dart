import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dawam/app/app.dart';
import 'package:dawam/features/auth/domain/session_models.dart';
import 'package:dawam/features/auth/presentation/bloc/session_bloc.dart';
import 'package:dawam/features/auth/presentation/pages/lock_page.dart';
import 'package:dawam/features/auth/presentation/pages/sign_in_page.dart';
import 'package:dawam/features/employees/domain/employee_models.dart';
import 'package:dawam/features/employees/presentation/pages/import_employees_page.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../support/fakes.dart';

class _ControlledFilePicker extends FilePicker {
  Completer<FilePickerResult?>? pickCompleter;
  int pickCalls = 0;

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
  }) {
    pickCalls += 1;
    pickCompleter = Completer<FilePickerResult?>();
    return pickCompleter!.future;
  }
}

class _CountingEmployeeRepository extends EmptyEmployeeRepository {
  int previewCalls = 0;

  @override
  Future<ImportPreview> previewImport({
    required String companyId,
    required String fileName,
    required List<int> bytes,
    String? defaultBranchId,
  }) async {
    previewCalls += 1;
    return ImportPreview(
      previewId: 'prev-$previewCalls',
      fileName: fileName,
      validRows: 1,
      errors: const [],
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('manager session locks immediately on background', (
    tester,
  ) async {
    final auth = FakeAuthRepository()
      ..user = const ManagerIdentity(
        userId: 'u1',
        email: 'manager@example.com',
        emailConfirmed: true,
      );
    await tester.pumpWidget(
      DawamApp(
        dependencies: fakeDependencies(auth: auth),
        locale: const Locale('en'),
      ),
    );
    await tester.pumpAndSettle();

    final bloc = tester.element(find.byType(MaterialApp)).read<SessionBloc>();
    expect(bloc.state.status, AuthStatus.locked);
    await unlockRestoredManager(tester);
    expect(bloc.state.status, AuthStatus.authenticated);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(bloc.state.status, AuthStatus.locked);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
  });

  testWidgets(
    'Q16 fail-closed: pausing during system file picker immediately locks manager and completes once after unlock',
    (tester) async {
      final picker = _ControlledFilePicker();
      FilePicker.platform = picker;
      final employees = _CountingEmployeeRepository();
      final auth = FakeAuthRepository()
        ..user = const ManagerIdentity(
          userId: 'u1',
          email: 'manager@example.com',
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

      final router = GoRouter.of(tester.element(find.byType(Navigator)));
      router.go('/manager/c1/employees/import');
      await tester.pumpAndSettle();
      expect(find.byType(ImportEmployeesPage), findsOneWidget);

      // Open system file picker.
      await tester.tap(find.text('Choose Excel or CSV file'));
      await tester.pump();
      expect(picker.pickCalls, 1);

      // OS pauses activity (picker, Home, app switch, or screen lock) -> MUST lock immediately.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      final bloc = tester.element(find.byType(MaterialApp)).read<SessionBloc>();
      expect(bloc.state.status, AuthStatus.locked);
      expect(find.byType(ManagerLockPage), findsOneWidget);

      // User picks a file and returns to app; preview MUST NOT run until unlocked.
      picker.pickCompleter!.complete(
        FilePickerResult([
          PlatformFile(
            name: 'staff.csv',
            size: 16,
            bytes: Uint8List.fromList(utf8.encode('name\nNadia\n')),
          ),
        ]),
      );
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(bloc.state.status, AuthStatus.locked);
      expect(find.byType(ManagerLockPage), findsOneWidget);
      expect(employees.previewCalls, 0);

      // Unlocking reveals ImportEmployeesPage in place and previews exactly once.
      await tester.tap(find.text('Unlock with device'));
      await tester.pumpAndSettle();
      expect(bloc.state.status, AuthStatus.authenticated);
      expect(find.byType(ManagerLockPage), findsNothing);
      expect(employees.previewCalls, 1);
      expect(find.text('Selected file: staff.csv'), findsOneWidget);
      expect(find.text('Valid rows: 1'), findsOneWidget);
    },
  );

  testWidgets(
    'Q16 fail-closed: cancelling picker after lock or tapping Sign in again discards result cleanly',
    (tester) async {
      final picker = _ControlledFilePicker();
      FilePicker.platform = picker;
      final employees = _CountingEmployeeRepository();
      final auth = FakeAuthRepository()
        ..user = const ManagerIdentity(
          userId: 'u1',
          email: 'manager@example.com',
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

      final router = GoRouter.of(tester.element(find.byType(Navigator)));
      router.go('/manager/c1/employees/import');
      await tester.pumpAndSettle();

      // Open picker -> pause (locks) -> cancel picker -> unlock -> clean state.
      await tester.tap(find.text('Choose Excel or CSV file'));
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      picker.pickCompleter!.complete(null);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(find.byType(ManagerLockPage), findsOneWidget);

      await tester.tap(find.text('Unlock with device'));
      await tester.pumpAndSettle();
      expect(employees.previewCalls, 0);

      // Open picker again -> pause -> pick file -> choose "Sign in again" -> discarded!
      await tester.tap(find.text('Choose Excel or CSV file'));
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      picker.pickCompleter!.complete(
        FilePickerResult([
          PlatformFile(
            name: 'aborted.csv',
            size: 16,
            bytes: Uint8List.fromList(utf8.encode('name\nOmar\n')),
          ),
        ]),
      );
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();

      await tester.tap(find.text('Sign in again'));
      await tester.pumpAndSettle();
      expect(find.byType(ManagerSignInPage), findsOneWidget);
      expect(employees.previewCalls, 0);
    },
  );
}
