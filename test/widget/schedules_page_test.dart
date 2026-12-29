import 'package:dawam/app/app.dart';
import 'package:dawam/features/auth/domain/session_models.dart';
import 'package:dawam/features/schedules/domain/schedule_models.dart';
import 'package:dawam/features/schedules/domain/schedule_repository.dart';
import 'package:dawam/features/schedules/presentation/pages/schedules_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../support/fakes.dart';

class RecordingScheduleRepository implements ScheduleRepository {
  DateTime? savedOn;

  @override
  Future<ScheduleSummary> load(
    String companyId, {
    String? branchId,
    String? employeeId,
  }) async {
    return const ScheduleSummary(
      branchName: 'HQ',
      effectiveOn: '2026-04-01',
      inherited: false,
      startHm: '09:00',
      endHm: '17:00',
      restWeekday: DateTime.friday,
      days: [
        ScheduleDay(weekday: 1, startHm: '09:00', endHm: '17:00'),
        ScheduleDay(weekday: 6, startHm: '10:00', endHm: '14:00'),
      ],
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
    savedOn = effectiveOn;
  }

  @override
  Future<void> saveExceptionsBulk({
    required String companyId,
    required List<String> employeeIds,
    required ScheduleException exception,
    required bool resolveConflict,
  }) async {}

  @override
  Future<void> saveSchedulesBulk({
    required String companyId,
    required List<String> employeeIds,
    required String startHm,
    required String endHm,
    required DateTime effectiveOn,
    Map<String, Map<String, String>?>? weekPattern,
  }) async {
    savedOn = effectiveOn;
  }

  @override
  Future<String?> saveException({
    required String companyId,
    required ScheduleException exception,
    required bool resolveConflict,
  }) async => null;
}

void main() {
  testWidgets('schedule page shows the effective date and actual weekdays', (
    tester,
  ) async {
    final auth = FakeAuthRepository()
      ..user = const ManagerIdentity(
        userId: 'u1',
        email: 'manager@example.test',
        emailConfirmed: true,
      );
    final schedules = RecordingScheduleRepository();
    await tester.pumpWidget(
      DawamApp(
        dependencies: fakeDependencies(
          auth: auth,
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
    expect(find.text('2026-04-01'), findsOneWidget);
    expect(find.text('Monday: 09:00 – 17:00'), findsOneWidget);
    expect(find.text('Saturday: 10:00 – 14:00'), findsOneWidget);
  });
}
