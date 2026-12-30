import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../features/alerts/presentation/pages/alerts_page.dart';
import '../features/activity_log/presentation/pages/activity_log_page.dart';
import '../features/attendance/domain/punch_models.dart';
import '../features/attendance/presentation/bloc/punch_bloc.dart';
import '../features/attendance/presentation/pages/offline_page.dart';
import '../features/attendance/presentation/pages/outside_range_page.dart';
import '../features/attendance/presentation/pages/punch_page.dart';
import '../features/attendance/presentation/pages/punch_receipt_page.dart';
import '../features/attendance/presentation/pages/scan_qr_page.dart';
import '../features/attendance/presentation/pages/unknown_outcome_page.dart';
import '../features/attendance/presentation/pages/verify_location_page.dart';
import '../features/attendance/presentation/pages/verifying_page.dart';
import '../features/attendance/presentation/pages/welcome_page.dart';
import '../features/auth/domain/session_models.dart';
import '../features/auth/presentation/bloc/session_bloc.dart';
import '../features/auth/presentation/pages/auth_callback_page.dart';
import '../features/auth/presentation/pages/lock_page.dart';
import '../features/auth/presentation/pages/register_page.dart';
import '../features/auth/presentation/pages/reset_password_page.dart';
import '../features/auth/presentation/pages/sign_in_page.dart';
import '../features/auth/presentation/pages/verify_email_page.dart';
import '../features/dashboard/presentation/pages/dashboard_page.dart';
import '../features/employees/presentation/pages/add_employee_page.dart';
import '../features/employees/presentation/pages/employee_profile_page.dart';
import '../features/employees/presentation/pages/employees_page.dart';
import '../features/employees/presentation/pages/import_employees_page.dart';
import '../features/employees/presentation/pages/manage_employment_page.dart';
import '../features/organizations/presentation/pages/companies_branches_page.dart';
import '../features/reviews/presentation/pages/add_movement_page.dart';
import '../features/organizations/presentation/pages/company_picker_page.dart';
import '../features/organizations/presentation/pages/create_company_page.dart';
import '../features/organizations/presentation/pages/edit_branch_page.dart';
import '../features/periods/presentation/pages/closed_month_page.dart';
import '../features/periods/presentation/pages/month_closure_page.dart';
import '../features/periods/presentation/pages/review_closure_page.dart';
import '../features/reports/presentation/pages/report_results_page.dart';
import '../features/reports/presentation/pages/reports_page.dart';
import '../features/reviews/presentation/pages/correct_record_page.dart';
import '../features/schedules/presentation/pages/leave_missions_page.dart';
import '../features/schedules/presentation/pages/schedules_page.dart';
import '../features/sessions/presentation/pages/branch_link_page.dart';
import '../features/sessions/presentation/pages/branch_qr_page.dart';
import '../features/sessions/presentation/pages/branch_session_page.dart';
import '../features/settings/presentation/pages/more_page.dart';
import '../features/settings/presentation/pages/settings_page.dart';
import 'company_flow_coordinator.dart';
import 'connectivity_cubit.dart';
import 'os_sheet_guard.dart';

GoRouter createRouter({
  required SessionBloc sessionBloc,
  required ConnectivityCubit connectivityCubit,
  required CompanyFlowCoordinator coordinator,
  required PunchBloc punchBloc,
}) {
  return GoRouter(
    initialLocation: '/',
    refreshListenable: GoRouterRefresh([
      sessionBloc.stream,
      connectivityCubit.stream,
      punchBloc.stream,
    ]),
    redirect: (context, state) {
      final path = state.uri.path;
      final online = connectivityCubit.state;
      final unresolved = punchBloc.state.unresolved;
      if (!online && path != '/reconnect') {
        return '/reconnect';
      }
      if (online && path == '/reconnect') {
        if (punchBloc.state.phase == PunchPhase.receipt) {
          return '/punch/receipt';
        }
        return unresolved ? '/punch/unknown' : '/';
      }
      if (online &&
          punchBloc.state.phase == PunchPhase.unknown &&
          !punchBloc.state.recoveryParked &&
          path != '/punch/unknown') {
        return '/punch/unknown';
      }

      final session = sessionBloc.state;
      final managerPath =
          path.startsWith('/manager') || path == '/auth/company';
      final branchLink = path == '/branch' || state.uri.host == 'branch';

      if (branchLink) {
        // Branch QR never restores or opens a manager session, and never
        // auto-submits an active or stale punch attempt.
        final token = state.uri.queryParameters['token']?.trim() ?? '';
        if (path == '/branch' && token.isNotEmpty) {
          return '/punch?branchToken=${Uri.encodeQueryComponent(token)}';
        }
        return null;
      }

      if (path == '/punch/scan') {
        final externalToken = state.uri.queryParameters['token']?.trim() ?? '';
        if (externalToken.isNotEmpty) {
          return '/punch?branchToken=${Uri.encodeQueryComponent(externalToken)}';
        }
      }

      if (session.status == AuthStatus.locked &&
          managerPath &&
          path != '/auth/lock' &&
          !OsSheetGuard.active) {
        return '/auth/lock';
      }

      if (managerPath &&
          session.status != AuthStatus.authenticated &&
          session.status != AuthStatus.locked) {
        return '/auth/sign-in';
      }

      if (path.startsWith('/manager/') && path != '/manager/companies') {
        final companyId = state.pathParameters['companyId'];
        if (companyId != null &&
            coordinator.companyId != null &&
            coordinator.companyId != companyId) {
          return '/manager/companies';
        }
      }
      return null;
    },
    routes: [
      GoRoute(path: '/', builder: (context, state) => const WelcomePage()),
      GoRoute(
        path: '/punch',
        builder: (context, state) => PunchPage(
          initialAction: PunchActionWire.parse(
            state.uri.queryParameters['action'],
          ),
          externalBranchToken: state.uri.queryParameters['branchToken'],
        ),
      ),
      GoRoute(
        path: '/punch/scan',
        builder: (context, state) => const ScanQrPage(),
      ),
      GoRoute(
        path: '/punch/location',
        builder: (context, state) => const VerifyLocationPage(),
      ),
      GoRoute(
        path: '/punch/verifying',
        builder: (context, state) => const VerifyingPage(),
      ),
      GoRoute(
        path: '/punch/receipt',
        builder: (context, state) => const PunchReceiptPage(),
      ),
      GoRoute(
        path: '/punch/outside',
        builder: (context, state) => const OutsideRangePage(),
      ),
      GoRoute(
        path: '/punch/unknown',
        builder: (context, state) => const UnknownOutcomePage(),
      ),
      GoRoute(
        path: '/reconnect',
        builder: (context, state) => const OfflinePage(),
      ),
      GoRoute(
        path: '/auth/sign-in',
        builder: (context, state) => const ManagerSignInPage(),
      ),
      GoRoute(
        path: '/auth/register',
        builder: (context, state) => const RegisterPage(),
      ),
      GoRoute(
        path: '/auth/verify',
        builder: (context, state) => const VerifyEmailPage(),
      ),
      GoRoute(
        path: '/auth/recovery',
        builder: (context, state) => const ResetPasswordPage(),
      ),
      GoRoute(
        path: '/auth/lock',
        builder: (context, state) => const ManagerLockPage(),
      ),
      GoRoute(
        path: '/auth/callback',
        builder: (context, state) =>
            AuthCallbackPage(uri: state.uri, recovery: false),
      ),
      GoRoute(
        path: '/auth/company',
        builder: (context, state) => const CreateCompanyPage(),
      ),
      GoRoute(
        path: '/branch',
        builder: (context, state) =>
            BranchLinkPage(token: state.uri.queryParameters['token']),
      ),
      GoRoute(
        path: '/manager/companies',
        builder: (context, state) => const CompanyPickerPage(),
      ),
      GoRoute(
        path: '/manager/:companyId',
        builder: (context, state) =>
            DashboardPage(companyId: state.pathParameters['companyId']!),
      ),
      GoRoute(
        path: '/manager/:companyId/employees',
        builder: (context, state) =>
            EmployeesPage(companyId: state.pathParameters['companyId']!),
      ),
      GoRoute(
        path: '/manager/:companyId/employees/new',
        builder: (context, state) =>
            AddEmployeePage(companyId: state.pathParameters['companyId']!),
      ),
      GoRoute(
        path: '/manager/:companyId/employees/import',
        builder: (context, state) =>
            ImportEmployeesPage(companyId: state.pathParameters['companyId']!),
      ),
      GoRoute(
        path: '/manager/:companyId/employees/:id',
        builder: (context, state) => EmployeeProfilePage(
          companyId: state.pathParameters['companyId']!,
          employeeId: state.pathParameters['id']!,
        ),
      ),
      GoRoute(
        path: '/manager/:companyId/employees/:id/movements/new',
        builder: (context, state) => AddMovementPage(
          companyId: state.pathParameters['companyId']!,
          employeeId: state.pathParameters['id']!,
        ),
      ),
      GoRoute(
        path: '/manager/:companyId/employees/:id/manage',
        builder: (context, state) => ManageEmploymentPage(
          companyId: state.pathParameters['companyId']!,
          employeeId: state.pathParameters['id']!,
        ),
      ),
      GoRoute(
        path: '/manager/:companyId/org',
        builder: (context, state) => CompaniesBranchesPage(
          companyId: state.pathParameters['companyId']!,
        ),
      ),
      GoRoute(
        path: '/manager/:companyId/branches/:id',
        builder: (context, state) => EditBranchPage(
          companyId: state.pathParameters['companyId']!,
          branchId: state.pathParameters['id']!,
        ),
      ),
      GoRoute(
        path: '/manager/:companyId/schedules',
        builder: (context, state) =>
            SchedulesPage(companyId: state.pathParameters['companyId']!),
      ),
      GoRoute(
        path: '/manager/:companyId/exceptions',
        builder: (context, state) =>
            LeaveMissionsPage(companyId: state.pathParameters['companyId']!),
      ),
      GoRoute(
        path: '/manager/:companyId/sessions/:branchId',
        builder: (context, state) => BranchSessionPage(
          companyId: state.pathParameters['companyId']!,
          branchId: state.pathParameters['branchId']!,
        ),
      ),
      GoRoute(
        path: '/manager/:companyId/sessions/:branchId/qr',
        builder: (context, state) => BranchQrPage(
          companyId: state.pathParameters['companyId']!,
          branchId: state.pathParameters['branchId']!,
        ),
      ),
      GoRoute(
        path: '/manager/:companyId/activity-log',
        builder: (context, state) => ActivityLogPage(
          companyId: state.pathParameters['companyId']!,
        ),
      ),
      GoRoute(
        path: '/manager/:companyId/alerts',
        builder: (context, state) =>
            AlertsPage(companyId: state.pathParameters['companyId']!),
      ),
      GoRoute(
        path: '/manager/:companyId/reviews/:id',
        builder: (context, state) => CorrectRecordPage(
          companyId: state.pathParameters['companyId']!,
          reviewId: state.pathParameters['id']!,
        ),
      ),
      GoRoute(
        path: '/manager/:companyId/punches/:id',
        builder: (context, state) => CorrectRecordPage(
          companyId: state.pathParameters['companyId']!,
          reviewId: state.pathParameters['id']!,
          punchId: state.pathParameters['id']!,
        ),
      ),
      GoRoute(
        path: '/manager/:companyId/reports',
        builder: (context, state) =>
            ReportsPage(companyId: state.pathParameters['companyId']!),
      ),
      GoRoute(
        path: '/manager/:companyId/reports/result',
        builder: (context, state) => ReportResultsPage(
          companyId: state.pathParameters['companyId']!,
          runId: state.uri.queryParameters['runId'],
          kind: state.uri.queryParameters['kind'] ?? 'summary',
          branchId: state.uri.queryParameters['branchId'],
          departmentId: state.uri.queryParameters['departmentId'],
          employeeId: state.uri.queryParameters['employeeId'],
          from: state.uri.queryParameters['from'],
          to: state.uri.queryParameters['to'],
          status: state.uri.queryParameters['status'],
        ),
      ),
      GoRoute(
        path: '/manager/:companyId/periods',
        builder: (context, state) =>
            MonthClosurePage(companyId: state.pathParameters['companyId']!),
      ),
      GoRoute(
        path: '/manager/:companyId/periods/review',
        builder: (context, state) => ReviewClosurePage(
          companyId: state.pathParameters['companyId']!,
          branchId: state.uri.queryParameters['branchId'] ?? '',
          month: state.uri.queryParameters['month'] ?? '',
        ),
      ),
      GoRoute(
        path: '/manager/:companyId/periods/closed',
        builder: (context, state) => ClosedMonthPage(
          companyId: state.pathParameters['companyId']!,
          branchId: state.uri.queryParameters['branchId'] ?? '',
          month: state.uri.queryParameters['month'] ?? '',
        ),
      ),
      GoRoute(
        path: '/manager/:companyId/more',
        builder: (context, state) =>
            MorePage(companyId: state.pathParameters['companyId']!),
      ),
      GoRoute(
        path: '/manager/:companyId/settings',
        builder: (context, state) =>
            SettingsPage(companyId: state.pathParameters['companyId']!),
      ),
    ],
  );
}

class GoRouterRefresh extends ChangeNotifier {
  GoRouterRefresh(List<Stream<dynamic>> streams) {
    for (final stream in streams) {
      stream.listen((_) => notifyListeners());
    }
  }
}
