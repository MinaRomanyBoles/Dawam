import 'package:dawam/app/app.dart';
import 'package:dawam/features/auth/domain/session_models.dart';
import 'package:dawam/features/employees/domain/employee_models.dart';
import 'package:dawam/features/organizations/domain/org_models.dart';
import 'package:dawam/features/schedules/domain/schedule_models.dart';
import 'package:dawam/features/schedules/domain/schedule_repository.dart';
import 'package:dawam/features/schedules/presentation/pages/schedules_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../support/fakes.dart';

class _ScopeOrgRepository extends EmptyOrgRepository {
  @override
  Future<List<BranchSummary>> listBranches(String companyId) async => const [
    BranchSummary(id: 'b1', name: 'HQ'),
    BranchSummary(id: 'b2', name: 'Site'),
  ];
}

class _ScopeEmployeeRepository extends EmptyEmployeeRepository {
  @override
  Future<List<EmployeeSummary>> list(
    String companyId, {
    String query = '',
  }) async => const [
    EmployeeSummary(
      id: 'e1',
      code: '000001',
      name: 'Nadia',
      branchName: 'HQ',
      branchId: 'b1',
    ),
    EmployeeSummary(
      id: 'e2',
      code: '000002',
      name: 'Omar',
      branchName: 'Site',
      branchId: 'b2',
    ),
  ];
}

class _RecordingScheduleRepository implements ScheduleRepository {
  final List<Map<String, String?>> saves = [];
  final List<ScheduleException> exceptions = [];

  @override
  Future<ScheduleSummary> load(
    String companyId, {
    String? branchId,
    String? employeeId,
  }) async {
    return ScheduleSummary(
      branchName: branchId ?? 'Company',
      effectiveOn: '2026-04-01',
      inherited: employeeId == null && branchId != null,
      startHm: '09:00',
      endHm: '17:00',
      restWeekday: DateTime.friday,
      days: const [ScheduleDay(weekday: 1, startHm: '09:00', endHm: '17:00')],
      sourceScope: employeeId != null
          ? 'employee'
          : branchId != null
          ? 'branch'
          : 'company',
    );
  }

  @override
  Future<void> saveSchedule({
    required String companyId,
    required String startHm,
    required String endHm,
    required DateTime effectiveOn,
    String? branchId,
    String? employeeId,
    Map<String, Map<String, String>?>? weekPattern,
  }) async {
    saves.add({'branchId': branchId, 'employeeId': employeeId});
  }

  @override
  Future<void> saveSchedulesBulk({
    required String companyId,
    required List<String> employeeIds,
    required String startHm,
    required String endHm,
    required DateTime effectiveOn,
    Map<String, Map<String, String>?>? weekPattern,
  }) async {
    saves.add({'bulk': employeeIds.join(',')});
  }

  @override
  Future<String?> saveException({
    required String companyId,
    required ScheduleException exception,
    required bool resolveConflict,
  }) async {
    exceptions.add(exception);
    return null;
  }

  @override
  Future<void> saveExceptionsBulk({
    required String companyId,
    required List<String> employeeIds,
    required ScheduleException exception,
    required bool resolveConflict,
  }) async {
    exceptions.add(exception);
  }
}

void main() {
  Future<void> openSchedules(
    WidgetTester tester,
    _RecordingScheduleRepository schedules,
  ) async {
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
          organizationRepository: _ScopeOrgRepository(),
          employeeRepository: _ScopeEmployeeRepository(),
          scheduleRepository: schedules,
        ),
        locale: const Locale('en'),
      ),
    );
    await tester.pumpAndSettle();
    await unlockRestoredManager(tester);
    GoRouter.of(
      tester.element(find.byType(Navigator)),
    ).go('/manager/c1/schedules');
    await tester.pumpAndSettle();
    expect(find.byType(SchedulesPage), findsOneWidget);
  }

  testWidgets(
    'empty employee selection cannot save a company or branch schedule',
    (tester) async {
      final schedules = _RecordingScheduleRepository();
      await openSchedules(tester, schedules);

      await tester.tap(find.text('Employee'));
      await tester.pumpAndSettle();
      expect(find.text('Nadia • 000001'), findsOneWidget);

      await tester.tap(find.byType(CheckboxListTile).first);
      await tester.pumpAndSettle();
      expect(
        find.text('Select at least one employee before saving this schedule.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Add or edit shift'));
      await tester.pumpAndSettle();
      expect(find.text('Add or edit shift'), findsWidgets);
      expect(schedules.saves, isEmpty);
      expect(find.byType(AlertDialog), findsNothing);

      await tester.tap(find.text('Dated shift override'));
      await tester.pumpAndSettle();
      expect(schedules.exceptions, isEmpty);
      expect(find.byType(AlertDialog), findsNothing);
    },
  );

  testWidgets('changing to company scope clears employee selection', (
    tester,
  ) async {
    final schedules = _RecordingScheduleRepository();
    await openSchedules(tester, schedules);
    await tester.tap(find.text('Employee'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Company'));
    await tester.pumpAndSettle();
    expect(find.byType(CheckboxListTile), findsNothing);

    await tester.tap(find.text('Add or edit shift'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(schedules.saves, isNotEmpty);
    expect(schedules.saves.last['employeeId'], isNull);
    expect(schedules.saves.last['branchId'], isNull);
  });
}
