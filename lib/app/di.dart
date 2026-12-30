import '../core/config/app_config.dart';
import '../core/network/connectivity_monitor.dart';
import '../core/network/supabase_gateway.dart';
import '../features/alerts/data/supabase_alerts_repository.dart';
import '../features/alerts/domain/alerts_repository.dart';
import '../features/activity_log/data/supabase_audit_repository.dart';
import '../features/activity_log/domain/audit_repository.dart';
import '../features/attendance/data/device_location_gateway.dart';
import '../features/attendance/data/supabase_punch_repository.dart';
import '../features/attendance/domain/location_gateway.dart';
import '../features/attendance/domain/punch_repository.dart';
import '../features/auth/data/device_biometric_gateway.dart';
import '../features/auth/data/supabase_auth_repository.dart';
import '../features/auth/domain/auth_repository.dart';
import '../features/auth/domain/biometric_gateway.dart';
import '../features/dashboard/data/supabase_dashboard_repository.dart';
import '../features/dashboard/domain/dashboard_repository.dart';
import '../features/employees/data/supabase_employee_repository.dart';
import '../features/employees/domain/employee_repository.dart';
import '../features/organizations/data/supabase_organization_repository.dart';
import '../features/organizations/domain/organization_repository.dart';
import '../features/periods/data/supabase_period_repository.dart';
import '../features/periods/domain/period_repository.dart';
import '../features/reports/data/supabase_report_repository.dart';
import '../features/reports/domain/report_repository.dart';
import '../features/reviews/data/supabase_review_repository.dart';
import '../features/reviews/domain/review_repository.dart';
import '../features/schedules/data/supabase_schedule_repository.dart';
import '../features/schedules/domain/schedule_repository.dart';
import '../features/sessions/data/supabase_branch_session_repository.dart';
import '../features/sessions/domain/branch_session_repository.dart';
import '../features/settings/data/prefs_preferences_repository.dart';
import '../features/settings/domain/preferences_repository.dart';
import 'company_flow_coordinator.dart';

class AppDependencies {
  AppDependencies({
    required this.config,
    required this.gateway,
    required this.connectivity,
    required this.authRepository,
    required this.biometricGateway,
    required this.organizationRepository,
    required this.employeeRepository,
    required this.scheduleRepository,
    required this.sessionRepository,
    required this.punchRepository,
    required this.locationGateway,
    required this.dashboardRepository,
    required this.alertsRepository,
    required this.auditRepository,
    required this.reviewRepository,
    required this.reportRepository,
    required this.periodRepository,
    required this.preferencesRepository,
    required this.companyFlowCoordinator,
  });

  final AppConfig config;
  final SupabaseGateway gateway;
  final ConnectivityMonitor connectivity;
  final AuthRepository authRepository;
  final BiometricGateway biometricGateway;
  final OrganizationRepository organizationRepository;
  final EmployeeRepository employeeRepository;
  final ScheduleRepository scheduleRepository;
  final BranchSessionRepository sessionRepository;
  final PunchRepository punchRepository;
  final LocationGateway locationGateway;
  final DashboardRepository dashboardRepository;
  final AlertsRepository alertsRepository;
  final AuditRepository auditRepository;
  final ReviewRepository reviewRepository;
  final ReportRepository reportRepository;
  final PeriodRepository periodRepository;
  final PreferencesRepository preferencesRepository;
  final CompanyFlowCoordinator companyFlowCoordinator;

  factory AppDependencies.production({AppConfig? config}) {
    final resolved = config ?? AppConfig.fromEnvironment();
    final gateway = SupabaseGateway(resolved);
    return AppDependencies(
      config: resolved,
      gateway: gateway,
      connectivity: DeviceConnectivityMonitor(
        healthUrl: resolved.supabaseUrl.isEmpty
            ? null
            : '${resolved.supabaseUrl.replaceAll(RegExp(r'/$'), '')}/auth/v1/health',
      ),
      authRepository: SupabaseAuthRepository(gateway),
      biometricGateway: DeviceBiometricGateway(),
      organizationRepository: SupabaseOrganizationRepository(gateway),
      employeeRepository: SupabaseEmployeeRepository(gateway),
      scheduleRepository: SupabaseScheduleRepository(gateway),
      sessionRepository: SupabaseBranchSessionRepository(gateway),
      punchRepository: SupabasePunchRepository(gateway),
      locationGateway: DeviceLocationGateway(),
      dashboardRepository: SupabaseDashboardRepository(gateway),
      alertsRepository: SupabaseAlertsRepository(gateway),
      auditRepository: SupabaseAuditRepository(gateway),
      reviewRepository: SupabaseReviewRepository(gateway),
      reportRepository: SupabaseReportRepository(gateway),
      periodRepository: SupabasePeriodRepository(gateway),
      preferencesRepository: PrefsPreferencesRepository(),
      companyFlowCoordinator: CompanyFlowCoordinator(),
    );
  }
}
