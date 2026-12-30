import 'package:dawam/app/app.dart';
import 'package:dawam/core/design/aurora_widgets.dart';
import 'package:dawam/features/activity_log/domain/audit_event.dart';
import 'package:dawam/features/activity_log/domain/audit_filters.dart';
import 'package:dawam/features/activity_log/domain/audit_repository.dart';
import 'package:dawam/features/auth/domain/session_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../support/fakes.dart';

class _ActivityRepository implements AuditRepository {
  @override
  Future<List<AuditEvent>> list({
    required String companyId,
    required AuditFilters filters,
    AuditEvent? before,
    int limit = 30,
  }) async => [
    AuditEvent(
      id: 'event-1',
      actorId: 'manager-1',
      actorName: 'Manager A',
      entityType: 'employee',
      entityKey: 'employee-1',
      action: 'update',
      reason: 'Corrected profile',
      oldValues: const {'name': 'Ahmed'},
      newValues: const {'name': 'Mohamed'},
      eventTime: DateTime.utc(2026, 12, 30, 10),
    ),
  ];
}

void main() {
  testWidgets('manager can open the activity log from More', (tester) async {
    final auth = FakeAuthRepository()
      ..user = const ManagerIdentity(
        userId: 'manager-1',
        email: 'manager@example.test',
        emailConfirmed: true,
      );

    await tester.pumpWidget(
      DawamApp(
        dependencies: fakeDependencies(
          auth: auth,
          auditRepository: _ActivityRepository(),
        ),
        locale: const Locale('en'),
      ),
    );
    await tester.pumpAndSettle();
    await unlockRestoredManager(tester);

    GoRouter.of(tester.element(find.byType(Navigator))).go('/manager/c1/more');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Administrative activity'));
    await tester.pumpAndSettle();

    expect(find.text('Search activity'), findsOneWidget);
    expect(find.textContaining('Manager A'), findsOneWidget);
    expect(find.text('Updated · Employee'), findsOneWidget);
    await tester.tap(find.text('Updated · Employee'));
    await tester.pumpAndSettle();
    expect(find.text('Previous value: Ahmed'), findsOneWidget);
    expect(find.text('New value: Mohamed'), findsOneWidget);
  });

  testWidgets('activity log uses Arabic RTL layout', (tester) async {
    final auth = FakeAuthRepository()
      ..user = const ManagerIdentity(
        userId: 'manager-1',
        email: 'manager@example.test',
        emailConfirmed: true,
      );

    await tester.pumpWidget(
      DawamApp(
        dependencies: fakeDependencies(
          auth: auth,
          auditRepository: _ActivityRepository(),
        ),
        locale: const Locale('ar'),
      ),
    );
    await tester.pumpAndSettle();
    await unlockRestoredManager(tester);

    GoRouter.of(
      tester.element(find.byType(Navigator)),
    ).go('/manager/c1/activity-log');
    await tester.pumpAndSettle();

    expect(find.text('سجل النشاط الإداري'), findsOneWidget);
    expect(
      Directionality.of(tester.element(find.byType(AuroraScaffold).last)),
      TextDirection.rtl,
    );
  });
}
