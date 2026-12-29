import 'dart:async';

import 'package:dawam/app/app.dart';
import 'package:dawam/app/company_flow_coordinator.dart';
import 'package:dawam/features/auth/domain/session_models.dart';
import 'package:dawam/features/dashboard/domain/dashboard_models.dart';
import 'package:dawam/features/dashboard/domain/dashboard_repository.dart';
import 'package:dawam/features/dashboard/presentation/pages/dashboard_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../support/fakes.dart';

class DelayedDashboardRepository implements DashboardRepository {
  DelayedDashboardRepository(this.delayA);

  final Completer<void> delayA;
  final reads = <String>[];

  @override
  Future<DashboardSnapshot> read(String companyId, {String? branchId}) async {
    reads.add(companyId);
    if (companyId == 'company-a') {
      await delayA.future;
    }
    return DashboardSnapshot(
      managerName: 'Sara',
      companyName: companyId == 'company-a' ? 'Company A' : 'Company B',
      branchName: 'HQ',
      present: companyId == 'company-a' ? 1 : 2,
      absent: 0,
      incomplete: 0,
      alertCount: 0,
      reviewCount: 0,
      updatedAt: DateTime.utc(2026, 12, 24, 7),
      recent: const [],
    );
  }
}

void main() {
  testWidgets(
    'a delayed company A dashboard reply is discarded after switching to B',
    (tester) async {
      final delayA = Completer<void>();
      final dashboard = DelayedDashboardRepository(delayA);
      final coordinator = CompanyFlowCoordinator()..selectCompany('company-a');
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
            dashboardRepository: dashboard,
            coordinator: coordinator,
          ),
          locale: const Locale('en'),
        ),
      );
      await tester.pumpAndSettle();
      await unlockRestoredManager(tester);
      final router = GoRouter.of(tester.element(find.byType(Navigator)));
      coordinator.selectCompany('company-a');
      router.go('/manager/company-a');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byType(DashboardPage), findsOneWidget);
      expect(find.text('Company A / All branches'), findsNothing);
      expect(dashboard.reads, contains('company-a'));

      coordinator.selectCompany('company-b');
      router.go('/manager/company-b');
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
      expect(dashboard.reads, contains('company-b'));
      expect(find.text('Company B / All branches'), findsOneWidget);
      expect(find.text('Company A / All branches'), findsNothing);

      delayA.complete();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Company B / All branches'), findsOneWidget);
      expect(find.text('Company A / All branches'), findsNothing);
      expect(coordinator.companyId, 'company-b');
      expect(dashboard.reads, containsAll(['company-a', 'company-b']));
    },
  );
}
