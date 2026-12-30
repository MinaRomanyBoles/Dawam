import 'dart:async';

import 'package:dawam/app/company_flow_coordinator.dart';
import 'package:dawam/features/auth/presentation/bloc/session_bloc.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dawam/app/di.dart';
import 'package:dawam/core/config/app_config.dart';
import 'package:dawam/core/network/app_failure.dart';
import 'package:dawam/core/network/connectivity_monitor.dart';
import 'package:dawam/core/network/supabase_gateway.dart';
import 'package:dawam/features/alerts/domain/alert_models.dart';
import 'package:dawam/features/alerts/domain/alerts_repository.dart';
import 'package:dawam/features/activity_log/domain/audit_event.dart';
import 'package:dawam/features/activity_log/domain/audit_filters.dart';
import 'package:dawam/features/activity_log/domain/audit_repository.dart';
import 'package:dawam/features/attendance/domain/location_gateway.dart';
import 'package:dawam/features/attendance/domain/punch_models.dart';
import 'package:dawam/features/attendance/domain/punch_repository.dart';
import 'package:dawam/features/auth/domain/auth_repository.dart';
import 'package:dawam/features/auth/domain/biometric_gateway.dart';
import 'package:dawam/features/auth/domain/session_models.dart';
import 'package:dawam/features/dashboard/domain/dashboard_models.dart';
import 'package:dawam/features/dashboard/domain/dashboard_repository.dart';
import 'package:dawam/features/employees/domain/employee_models.dart';
import 'package:dawam/features/employees/domain/employee_repository.dart';
import 'package:dawam/features/organizations/domain/org_models.dart';
import 'package:dawam/features/organizations/domain/organization_repository.dart';
import 'package:dawam/features/periods/domain/period_models.dart';
import 'package:dawam/features/periods/domain/period_repository.dart';
import 'package:dawam/features/reports/domain/report_models.dart';
import 'package:dawam/features/reports/domain/report_repository.dart';
import 'package:dawam/features/reviews/domain/review_models.dart';
import 'package:dawam/features/reviews/domain/review_repository.dart';
import 'package:dawam/features/schedules/domain/schedule_models.dart';
import 'package:dawam/features/schedules/domain/schedule_repository.dart';
import 'package:dawam/features/sessions/domain/branch_session_repository.dart';
import 'package:dawam/features/sessions/domain/session_models.dart';
import 'package:dawam/features/settings/domain/preferences_repository.dart';

class FakeConnectivity implements ConnectivityMonitor {
  FakeConnectivity({this.onlineValue = true});
  bool onlineValue;
  final _controller = StreamController<bool>.broadcast();

  @override
  Stream<bool> get online => _controller.stream;

  @override
  Future<bool> isOnline() async => onlineValue;

  void setOnline(bool value) {
    onlineValue = value;
    _controller.add(value);
  }
}

class FakeAuthRepository implements AuthRepository {
  ManagerIdentity? user;
  AppFailure? nextFailure;
  bool signInConfirmsEmail = true;

  void _throwIfNeeded() {
    final failure = nextFailure;
    if (failure != null) {
      nextFailure = null;
      throw failure;
    }
  }

  @override
  Future<ManagerIdentity?> currentUser() async => user;

  @override
  Future<ManagerIdentity> signIn({
    required String email,
    required String password,
  }) async {
    _throwIfNeeded();
    user = ManagerIdentity(
      userId: 'u1',
      email: email,
      emailConfirmed: signInConfirmsEmail,
    );
    return user!;
  }

  @override
  Future<void> register({
    required String fullName,
    required String email,
    required String password,
  }) async {
    _throwIfNeeded();
  }

  @override
  Future<void> resendVerification(String email) async {}

  @override
  Future<void> sendRecovery(String email) async {}

  @override
  Future<void> signInWithGoogle() async {}

  @override
  Future<void> linkGoogle() async {}

  @override
  Future<void> handleAuthCallback(Uri uri) async {
    final code = uri.queryParameters['code'];
    if (code == null ||
        code.isEmpty ||
        code == 'expired' ||
        code == 'cancelled') {
      throw StateError('pkce_failed');
    }
    user = ManagerIdentity(
      userId: 'u1',
      email: user?.email ?? 'manager@example.test',
      emailConfirmed: true,
    );
  }

  @override
  Future<void> handleRecoveryCallback(Uri uri) async {
    final code = uri.queryParameters['code'];
    if (code == null ||
        code.isEmpty ||
        code == 'expired' ||
        code == 'cancelled') {
      throw StateError('pkce_failed');
    }
  }

  @override
  Future<void> updatePassword(String password) async {}

  @override
  Future<void> signOut() async {
    user = null;
  }
}

class FakeBiometricGateway implements BiometricGateway {
  bool result = true;

  @override
  Future<bool> canCheck() async => true;

  @override
  Future<bool> authenticate({required String reason}) async => result;
}

class FakePreferencesRepository implements PreferencesRepository {
  LanguagePreference preference = LanguagePreference.device;

  @override
  Future<LanguagePreference> loadLanguage() async => preference;

  @override
  Future<void> saveLanguage(LanguagePreference preference) async {
    this.preference = preference;
  }
}

class FakePunchRepository implements PunchRepository {
  @override
  Future<PreparePunchResult> prepare({
    required String requestId,
    required String employeeCode,
    required String pin,
    required PunchAction action,
    String? branchToken,
  }) async {
    throw const ConfigFailure();
  }

  @override
  Future<PunchReceipt> record({
    required String requestId,
    required String challenge,
    String? branchToken,
    LocationReading? location,
  }) async {
    throw const ConfigFailure();
  }

  @override
  Future<PunchReceipt?> recover({
    required String requestId,
    required String employeeCode,
    required String pin,
    required PunchAction action,
  }) async {
    throw const ConfigFailure();
  }
}

class FakeLocationGateway implements LocationGateway {
  @override
  Future<bool> ensurePermission() async => true;

  @override
  Future<LocationReading> readOnce() async {
    return LocationReading(
      lat: 30,
      lng: 31,
      accuracyM: 8,
      measuredAt: DateTime.now().toUtc(),
    );
  }
}

class EmptyOrgRepository implements OrganizationRepository {
  @override
  Future<List<CompanySummary>> listCompanies() async => const [];

  @override
  Future<CompanySummary> createCompany({
    required String name,
    String? firstBranch,
    int? firstBranchRadiusM,
    String? department,
  }) async => CompanySummary(id: 'c1', name: name, branchCount: 0);

  @override
  Future<List<BranchSummary>> listBranches(String companyId) async => const [];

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
  }) async => BranchSummary(
    id: branchId ?? 'b1',
    name: name,
    latitude: latitude,
    longitude: longitude,
    verificationRadiusM: verificationRadiusM ?? 50,
    version: (expectedVersion ?? 0) + 1,
    departments: departments,
  );
}

class EmptyEmployeeRepository implements EmployeeRepository {
  @override
  Future<List<EmployeeSummary>> list(
    String companyId, {
    String query = '',
  }) async => const [];

  @override
  Future<EmployeeSummary> getById(String companyId, String employeeId) async =>
      const EmployeeSummary(
        id: 'e1',
        code: 'DW-1',
        name: 'Test',
        branchName: 'HQ',
      );

  @override
  Future<CreatedEmployee> create({
    required String companyId,
    required String name,
    required String branchId,
    String? departmentId,
    required DateTime hireDate,
  }) async => CreatedEmployee(
    employee: EmployeeSummary(
      id: 'e1',
      code: 'DW-1',
      name: name,
      branchName: branchId,
    ),
    pinOnce: '123456',
  );

  @override
  Future<String> resetPin(String companyId, String employeeId) async =>
      '123456';

  @override
  Future<ImportPreview> previewImport({
    required String companyId,
    required String fileName,
    required List<int> bytes,
    String? defaultBranchId,
  }) async => ImportPreview(
    previewId: 'p1',
    fileName: fileName,
    validRows: 0,
    errors: const [],
  );

  @override
  Future<List<ImportedEmployee>> commitImport({
    required String companyId,
    required String previewId,
    String? defaultBranchId,
  }) async => const [];

  @override
  Future<void> transfer({
    required String companyId,
    required String employeeId,
    required String branchId,
    required DateTime effectiveOn,
  }) async {}

  @override
  Future<void> terminate(String companyId, String employeeId) async {}

  @override
  Future<void> rehire(
    String companyId,
    String employeeId,
    String branchId,
  ) async {}
}

class EmptyScheduleRepository implements ScheduleRepository {
  @override
  Future<ScheduleSummary> load(
    String companyId, {
    String? branchId,
    String? employeeId,
  }) async {
    return const ScheduleSummary(
      branchName: 'HQ',
      effectiveOn: '2026-12-01',
      inherited: true,
      startHm: '09:00',
      endHm: '17:00',
      restWeekday: DateTime.friday,
      days: [
        ScheduleDay(weekday: 1, startHm: '09:00', endHm: '17:00'),
        ScheduleDay(weekday: 2, startHm: '09:00', endHm: '17:00'),
        ScheduleDay(weekday: 3, startHm: '09:00', endHm: '17:00'),
        ScheduleDay(weekday: 4, startHm: '09:00', endHm: '17:00'),
        ScheduleDay(weekday: 5, startHm: '09:00', endHm: '17:00'),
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
  }) async {}

  @override
  Future<String?> saveException({
    required String companyId,
    required ScheduleException exception,
    required bool resolveConflict,
  }) async => null;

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
  }) async {}
}

class EmptySessionRepository implements BranchSessionRepository {
  @override
  Future<BranchSessionSnapshot> load(String companyId, String branchId) async {
    return BranchSessionSnapshot(
      branchId: branchId,
      branchName: 'HQ',
      state: BranchSessionState.active,
      continuous: true,
      requiresQr: false,
      requiresLocation: false,
    );
  }

  @override
  Future<BranchSessionSnapshot> control({
    required String companyId,
    required String branchId,
    required String action,
    bool? continuous,
    bool? requiresQr,
    bool? requiresLocation,
    DateTime? until,
  }) => load(companyId, branchId);

  @override
  Future<String> issueQr(String companyId, String branchId) async =>
      'dawam://branch?token=issued';

  @override
  Future<String> rotateQr(String companyId, String branchId) async =>
      'dawam://branch?token=live';

  @override
  Future<String?> resolveBranchLink(Uri uri) async =>
      uri.queryParameters['token'];
}

class EmptyDashboardRepository implements DashboardRepository {
  @override
  Future<DashboardSnapshot> read(String companyId, {String? branchId}) async {
    return DashboardSnapshot(
      managerName: 'Sara',
      companyName: 'Co',
      branchName: 'HQ',
      present: 0,
      absent: 0,
      incomplete: 0,
      alertCount: 0,
      reviewCount: 0,
      updatedAt: DateTime.utc(2026, 12, 24, 7),
      recent: const [],
    );
  }
}

class EmptyAlertsRepository implements AlertsRepository {
  @override
  Future<List<AlertItem>> list(String companyId, {String? branchId}) async =>
      const [];
}

class EmptyAuditRepository implements AuditRepository {
  final List<AuditEvent> events = const [];

  @override
  Future<List<AuditEvent>> list({
    required String companyId,
    required AuditFilters filters,
    AuditEvent? before,
    int limit = 30,
  }) async => events;
}

class EmptyReviewRepository implements ReviewRepository {
  @override
  Future<MonthSummary> monthSummary(
    String companyId,
    String employeeId, {
    String? month,
  }) async =>
      const MonthSummary(recordedMinutes: 0, presentDays: 0, lateMinutes: 0);

  @override
  Future<List<ReviewDetail>> listHistory(
    String companyId,
    String employeeId,
  ) async => const [];

  @override
  Future<ReviewDetail> loadPunch(String companyId, String punchId) async {
    return load(companyId, punchId);
  }

  @override
  Future<ReviewDetail> load(String companyId, String reviewId) async {
    return ReviewDetail(
      id: 'r1',
      employeeName: 'Test',
      employeeCode: 'DW-1',
      shiftLabel: '09:00 – 17:00',
      checkInHm: '09:05',
      version: 1,
      workday: DateTime.utc(2026, 3, 2),
      candidateLocalDates: [DateTime.utc(2026, 3, 2)],
    );
  }

  @override
  Future<DateTime> amend({
    required String companyId,
    required String reviewId,
    required DateTime localDate,
    required String newExitHm,
    Duration? chosenOffset,
    required String reason,
    required int expectedVersion,
    required ReviewDetail preview,
    bool voided = false,
    String? action,
  }) async => DateTime.utc(2026, 3, 2, 15);

  @override
  Future<void> addMovement({
    required String companyId,
    required String employeeId,
    required String action,
    required DateTime localDate,
    required String hm,
    Duration? chosenOffset,
    required String reason,
  }) async {}

  @override
  Future<void> resolve({
    required String companyId,
    required String reviewId,
    required Map<String, dynamic> decision,
    required String reason,
  }) async {}
}

class EmptyReportRepository implements ReportRepository {
  ReportRun? last;

  @override
  Future<ReportRun?> readLast(String companyId, ReportFilters filters) async =>
      last;

  @override
  Future<ReportRun> refresh(String companyId, ReportFilters filters) async {
    last = ReportRun(
      id: 'run1',
      calculatedAt: DateTime.utc(2026, 12, 24, 7),
      stale: false,
      rows: const [],
    );
    return last!;
  }

  @override
  Future<ReportRun?> readRun(
    String companyId,
    String runId,
    ReportFilters filters,
  ) async => last;

  @override
  Future<String> exportCsv(
    String companyId,
    String runId, {
    ReportFilters? filters,
  }) async => 'code,name\n';
}

class EmptyPeriodRepository implements PeriodRepository {
  @override
  Future<List<PeriodCheck>> check(String companyId, String month) async =>
      const [];

  @override
  Future<void> close({
    required String companyId,
    required String branchId,
    required String month,
    required int previewVersion,
  }) async {}

  @override
  Future<ClosedMonthSummary> closedRecord({
    required String companyId,
    required String branchId,
    required String month,
  }) async {
    return ClosedMonthSummary(
      branchId: branchId,
      monthLabel: month,
      closedAt: DateTime.utc(2027, 1, 1),
      closedBy: 'Sara',
      employeeCount: 0,
      punchCount: 0,
      closureId: 'cl-1',
      revision: 1,
    );
  }

  @override
  Future<void> reopen({
    required String companyId,
    required String branchId,
    required String month,
    required String closureId,
    required int expectedRevision,
    required String reason,
  }) async {}
}

AppDependencies fakeDependencies({
  FakeConnectivity? connectivity,
  FakeAuthRepository? auth,
  BiometricGateway? biometricGateway,
  OrganizationRepository? organizationRepository,
  EmployeeRepository? employeeRepository,
  PunchRepository? punchRepository,
  LocationGateway? locationGateway,
  ReviewRepository? reviewRepository,
  ReportRepository? reportRepository,
  PeriodRepository? periodRepository,
  ScheduleRepository? scheduleRepository,
  DashboardRepository? dashboardRepository,
  AuditRepository? auditRepository,
  CompanyFlowCoordinator? coordinator,
}) {
  const config = AppConfig(supabaseUrl: '', supabaseAnonKey: '');
  return AppDependencies(
    config: config,
    gateway: SupabaseGateway(config),
    connectivity: connectivity ?? FakeConnectivity(),
    authRepository: auth ?? FakeAuthRepository(),
    biometricGateway: biometricGateway ?? FakeBiometricGateway(),
    organizationRepository: organizationRepository ?? EmptyOrgRepository(),
    employeeRepository: employeeRepository ?? EmptyEmployeeRepository(),
    scheduleRepository: scheduleRepository ?? EmptyScheduleRepository(),
    sessionRepository: EmptySessionRepository(),
    punchRepository: punchRepository ?? FakePunchRepository(),
    locationGateway: locationGateway ?? FakeLocationGateway(),
    dashboardRepository: dashboardRepository ?? EmptyDashboardRepository(),
    alertsRepository: EmptyAlertsRepository(),
    auditRepository: auditRepository ?? EmptyAuditRepository(),
    reviewRepository: reviewRepository ?? EmptyReviewRepository(),
    reportRepository: reportRepository ?? EmptyReportRepository(),
    periodRepository: periodRepository ?? EmptyPeriodRepository(),
    preferencesRepository: FakePreferencesRepository(),
    companyFlowCoordinator: coordinator ?? CompanyFlowCoordinator(),
  );
}

Future<void> unlockRestoredManager(WidgetTester tester) async {
  final bloc = tester.element(find.byType(MaterialApp)).read<SessionBloc>();
  for (var i = 0; i < 40; i++) {
    final status = bloc.state.status;
    if (status == AuthStatus.locked) {
      bloc.add(const SessionUnlockRequested());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      return;
    }
    if (status != AuthStatus.unknown) {
      return;
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
}
