import 'package:dawam/app/app.dart';
import 'package:dawam/features/auth/domain/session_models.dart';
import 'package:dawam/features/reports/domain/report_models.dart';
import 'package:dawam/features/reports/presentation/pages/report_results_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../support/fakes.dart';

void main() {
  testWidgets('daily report shows before-shift, after-shift, and rest hours', (
    tester,
  ) async {
    final auth = FakeAuthRepository()
      ..user = const ManagerIdentity(
        userId: 'u1',
        email: 'manager@example.test',
        emailConfirmed: true,
      );
    final reports = EmptyReportRepository()
      ..last = ReportRun(
        id: 'run-ot',
        calculatedAt: DateTime.utc(2026, 3, 2, 16),
        stale: false,
        rows: const [
          ReportRow(
            employeeName: 'Early Late',
            employeeCode: '260003',
            recorded: '08:45',
            late: '00:00',
            gaps: '00:00',
            shortfall: '00:00',
            overtime: '00:45',
            overtimeBefore: '00:30',
            overtimeAfter: '00:15',
            offDay: '00:00',
            workday: '2026-03-02',
            status: 'present',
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
    expect(find.text('Actual: 08:45'), findsOneWidget);
    expect(find.text('Overtime before shift: 00:30'), findsOneWidget);
    expect(find.text('Overtime after shift: 00:15'), findsOneWidget);
    expect(find.text('Rest or holiday hours: 00:00'), findsOneWidget);
    expect(find.text('Shortfall: 00:00'), findsOneWidget);
  });
}
