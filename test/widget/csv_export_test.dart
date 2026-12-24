import 'dart:typed_data';

import 'package:dawam/app/app.dart';
import 'package:dawam/features/auth/domain/session_models.dart';
import 'package:dawam/features/reports/domain/report_models.dart';
import 'package:dawam/features/reports/presentation/pages/report_results_page.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../support/fakes.dart';

class _FakeFilePicker extends FilePicker {
  _FakeFilePicker(this.path);
  final String? path;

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
    return path;
  }
}

void main() {
  Future<void> openResults(WidgetTester tester) async {
    final auth = FakeAuthRepository()
      ..user = const ManagerIdentity(
        userId: 'u1',
        email: 'manager@example.test',
        emailConfirmed: true,
      );
    final reports = EmptyReportRepository()
      ..last = ReportRun(
        id: 'run1',
        calculatedAt: DateTime.utc(2026, 12, 24, 7),
        stale: false,
        rows: const [
          ReportRow(
            employeeName: 'Test',
            employeeCode: '000001',
            recorded: '8:00',
            late: '0:00',
            gaps: '0:00',
            shortfall: '0:00',
            overtime: '0:00',
          ),
        ],
      );
    await tester.pumpWidget(
      DawamApp(
        dependencies: fakeDependencies(auth: auth, reportRepository: reports),
        locale: const Locale('en'),
      ),
    );
    await tester.pumpAndSettle();
    await unlockRestoredManager(tester);
    GoRouter.of(
      tester.element(find.byType(Navigator)),
    ).go('/manager/c1/reports/result');
    await tester.pumpAndSettle();
    expect(find.byType(ReportResultsPage), findsOneWidget);
  }

  testWidgets('CSV cancel shows no false success', (tester) async {
    FilePicker.platform = _FakeFilePicker(null);
    await openResults(tester);
    await tester.tap(find.text('Save CSV'));
    await tester.pumpAndSettle();
    expect(find.text('CSV was not saved.'), findsOneWidget);
    expect(find.text('CSV saved.'), findsNothing);
  });

  testWidgets('CSV save confirms the stored run export', (tester) async {
    FilePicker.platform = _FakeFilePicker('/tmp/dawam-report.csv');
    await openResults(tester);
    await tester.tap(find.text('Save CSV'));
    await tester.pumpAndSettle();
    expect(find.text('CSV saved.'), findsOneWidget);
    expect(find.text('CSV was not saved.'), findsNothing);
  });
}
