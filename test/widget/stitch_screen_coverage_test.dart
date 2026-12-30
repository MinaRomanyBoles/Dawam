import 'package:dawam/app/app.dart';
import 'package:dawam/features/alerts/presentation/pages/alerts_page.dart';
import 'package:dawam/features/attendance/presentation/pages/offline_page.dart';
import 'package:dawam/features/attendance/presentation/pages/outside_range_page.dart';
import 'package:dawam/features/attendance/presentation/pages/punch_page.dart';
import 'package:dawam/features/attendance/presentation/pages/punch_receipt_page.dart';
import 'package:dawam/features/attendance/presentation/pages/scan_qr_page.dart';
import 'package:dawam/features/attendance/presentation/pages/unknown_outcome_page.dart';
import 'package:dawam/features/attendance/presentation/pages/verify_location_page.dart';
import 'package:dawam/features/attendance/presentation/pages/verifying_page.dart';
import 'package:dawam/features/attendance/presentation/pages/welcome_page.dart';
import 'package:dawam/features/auth/domain/session_models.dart';
import 'package:dawam/features/auth/presentation/pages/lock_page.dart';
import 'package:dawam/features/auth/presentation/pages/register_page.dart';
import 'package:dawam/features/auth/presentation/pages/reset_password_page.dart';
import 'package:dawam/features/auth/presentation/pages/sign_in_page.dart';
import 'package:dawam/features/auth/presentation/pages/verify_email_page.dart';
import 'package:dawam/features/dashboard/presentation/pages/dashboard_page.dart';
import 'package:dawam/features/employees/presentation/pages/add_employee_page.dart';
import 'package:dawam/features/employees/presentation/pages/employee_profile_page.dart';
import 'package:dawam/features/employees/presentation/pages/employees_page.dart';
import 'package:dawam/features/employees/presentation/pages/import_employees_page.dart';
import 'package:dawam/features/employees/presentation/pages/manage_employment_page.dart';
import 'package:dawam/features/organizations/presentation/pages/companies_branches_page.dart';
import 'package:dawam/features/organizations/presentation/pages/company_picker_page.dart';
import 'package:dawam/features/organizations/presentation/pages/create_company_page.dart';
import 'package:dawam/features/organizations/presentation/pages/edit_branch_page.dart';
import 'package:dawam/features/periods/presentation/pages/closed_month_page.dart';
import 'package:dawam/features/periods/presentation/pages/month_closure_page.dart';
import 'package:dawam/features/periods/presentation/pages/review_closure_page.dart';
import 'package:dawam/features/reports/presentation/pages/report_results_page.dart';
import 'package:dawam/features/reports/presentation/pages/reports_page.dart';
import 'package:dawam/features/reviews/presentation/pages/correct_record_page.dart';
import 'package:dawam/features/schedules/presentation/pages/leave_missions_page.dart';
import 'package:dawam/features/schedules/presentation/pages/schedules_page.dart';
import 'package:dawam/features/sessions/presentation/pages/branch_qr_page.dart';
import 'package:dawam/features/sessions/presentation/pages/branch_session_page.dart';
import 'package:dawam/features/settings/presentation/pages/more_page.dart';
import 'package:dawam/features/settings/presentation/pages/settings_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../support/fakes.dart';

class _ScreenRef {
  const _ScreenRef(
    this.id,
    this.route,
    this.page, {
    this.manager = false,
    this.offline = false,
    this.en,
    this.ar,
  });
  final String id;
  final String route;
  final Type page;
  final bool manager;
  final bool offline;
  final String? en;
  final String? ar;
}

const _screens = <_ScreenRef>[
  _ScreenRef(
    'A01',
    '/',
    WelcomePage,
    en: 'Welcome to Dawam',
    ar: 'أهلاً بك في دوام',
  ),
  _ScreenRef(
    'A02',
    '/punch',
    PunchPage,
    en: 'Record attendance',
    ar: 'تسجيل حركة',
  ),
  _ScreenRef(
    'A03',
    '/punch/scan',
    ScanQrPage,
    en: 'Scan branch QR',
    ar: 'مسح الرمز',
  ),
  _ScreenRef('A04', '/punch/location', VerifyLocationPage),
  _ScreenRef('A05', '/punch/receipt', PunchReceiptPage),
  _ScreenRef(
    'A06',
    '/punch?action=out',
    PunchPage,
    en: 'Check out',
    ar: 'انصراف',
  ),
  _ScreenRef('A07', '/punch/receipt', PunchReceiptPage),
  _ScreenRef(
    'M01',
    '/auth/sign-in',
    ManagerSignInPage,
    en: 'Manager sign-in',
    ar: 'دخول المدير',
  ),
  _ScreenRef(
    'M02',
    '/manager/companies',
    CompanyPickerPage,
    manager: true,
    en: 'Nothing here yet',
    ar: 'لا يوجد محتوى بعد',
  ),
  _ScreenRef('M03', '/manager/c1', DashboardPage, manager: true),
  _ScreenRef(
    'M04',
    '/manager/c1/employees',
    EmployeesPage,
    manager: true,
    en: 'Employees',
    ar: 'الموظفون',
  ),
  _ScreenRef(
    'M05',
    '/manager/c1/employees/e1',
    EmployeeProfilePage,
    manager: true,
  ),
  _ScreenRef(
    'M06',
    '/manager/c1/alerts',
    AlertsPage,
    manager: true,
    en: 'Alerts',
    ar: 'مركز التنبيهات',
  ),
  _ScreenRef('M07', '/manager/c1/reviews/r1', CorrectRecordPage, manager: true),
  _ScreenRef(
    'M08',
    '/manager/c1/reports',
    ReportsPage,
    manager: true,
    en: 'Reports',
    ar: 'التقارير',
  ),
  _ScreenRef(
    'M09',
    '/manager/c1/reports/result',
    ReportResultsPage,
    manager: true,
  ),
  _ScreenRef(
    'M10',
    '/manager/c1/more',
    MorePage,
    manager: true,
    en: 'More',
    ar: 'المزيد',
  ),
  _ScreenRef(
    'M11',
    '/manager/c1/periods',
    MonthClosurePage,
    manager: true,
    en: 'Branch month closure',
    ar: 'إغلاق شهر الفرع',
  ),
  _ScreenRef(
    'M12',
    '/manager/c1/periods/review?branchId=b1&month=2026-04',
    ReviewClosurePage,
    manager: true,
    en: 'Review closure',
    ar: 'مراجعة الإغلاق',
  ),
  _ScreenRef(
    'M13',
    '/manager/c1/periods/closed?branchId=b1&month=2026-04',
    ClosedMonthPage,
    manager: true,
    en: 'Closed month record',
    ar: 'سجل الشهر المغلق',
  ),
  _ScreenRef(
    'B01',
    '/manager/c1/org',
    CompaniesBranchesPage,
    manager: true,
    en: 'Companies & branches',
    ar: 'الشركات والفروع',
  ),
  _ScreenRef(
    'B02',
    '/manager/c1/branches/b1',
    EditBranchPage,
    manager: true,
    en: 'Edit branch',
    ar: 'بيانات الفرع',
  ),
  _ScreenRef(
    'B03',
    '/manager/c1/schedules',
    SchedulesPage,
    manager: true,
    en: 'Work schedules',
    ar: 'جداول الدوام',
  ),
  _ScreenRef(
    'B04',
    '/manager/c1/exceptions',
    LeaveMissionsPage,
    manager: true,
    en: 'Leave & missions',
    ar: 'الإجازات والمأموريات',
  ),
  _ScreenRef(
    'B05',
    '/manager/c1/sessions/b1',
    BranchSessionPage,
    manager: true,
    en: 'Branch session',
    ar: 'جلسة الفرع',
  ),
  _ScreenRef('B06', '/manager/c1/sessions/b1/qr', BranchQrPage, manager: true),
  _ScreenRef(
    'B07',
    '/manager/c1/employees/new',
    AddEmployeePage,
    manager: true,
    en: 'Add employee',
    ar: 'إضافة موظف',
  ),
  _ScreenRef(
    'B08',
    '/manager/c1/employees/import',
    ImportEmployeesPage,
    manager: true,
    en: 'Import Excel/CSV',
    ar: 'استيراد الموظفين',
  ),
  _ScreenRef(
    'B09',
    '/manager/c1/employees/e1/manage',
    ManageEmploymentPage,
    manager: true,
    en: 'Manage employment',
    ar: 'إدارة الموظف',
  ),
  _ScreenRef(
    'B10',
    '/manager/c1/settings',
    SettingsPage,
    manager: true,
    en: 'Language & settings',
    ar: 'اللغة والإعدادات',
  ),
  _ScreenRef(
    'C01',
    '/auth/register',
    RegisterPage,
    en: 'Create manager account',
    ar: 'إنشاء حساب المدير',
  ),
  _ScreenRef(
    'C02',
    '/auth/verify',
    VerifyEmailPage,
    en: 'Verify email',
    ar: 'تأكيد البريد',
  ),
  _ScreenRef(
    'C03',
    '/auth/company',
    CreateCompanyPage,
    manager: true,
    en: 'Create company',
    ar: 'إنشاء شركة',
  ),
  _ScreenRef(
    'C04',
    '/auth/recovery',
    ResetPasswordPage,
    en: 'Reset password',
    ar: 'استعادة كلمة المرور',
  ),
  _ScreenRef(
    'C05',
    '/auth/lock',
    ManagerLockPage,
    manager: true,
    en: 'App locked',
    ar: 'التطبيق مقفل',
  ),
  _ScreenRef(
    'S01',
    '/punch/verifying',
    VerifyingPage,
    en: 'Verifying attendance',
    ar: 'جارٍ التحقق من التسجيل',
  ),
  _ScreenRef(
    'S02',
    '/manager/c1/reports/result',
    ReportResultsPage,
    manager: true,
    en: 'No saved result yet',
    ar: 'لا توجد نتيجة محفوظة',
  ),
  _ScreenRef(
    'S03',
    '/punch/outside',
    OutsideRangePage,
    en: 'Check-in failed',
    ar: 'تعذّر التسجيل',
  ),
  _ScreenRef(
    'S04',
    '/reconnect',
    OfflinePage,
    offline: true,
    en: "You're offline",
    ar: 'لا يوجد اتصال بالإنترنت',
  ),
  _ScreenRef(
    'S05',
    '/punch/unknown',
    UnknownOutcomePage,
    en: 'Unknown outcome',
    ar: 'لم نتأكد من التسجيل',
  ),
];

void main() {
  test('forty Stitch screen references are mapped', () {
    expect(_screens.map((item) => item.id).toSet().length, 40);
  });

  for (final locale in const [Locale('en'), Locale('ar')]) {
    for (final screen in _screens) {
      testWidgets('${screen.id} ${locale.languageCode} 320 and 200%', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(320, 720);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        final auth = FakeAuthRepository();
        if (screen.manager) {
          auth.user = const ManagerIdentity(
            userId: 'u1',
            email: 'manager@example.test',
            emailConfirmed: true,
          );
        }
        await tester.pumpWidget(
          DawamApp(
            dependencies: fakeDependencies(
              auth: auth,
              connectivity: FakeConnectivity(onlineValue: !screen.offline),
            ),
            locale: locale,
          ),
        );
        await tester.pumpAndSettle();
        if (screen.manager) {
          await unlockRestoredManager(tester);
        }
        GoRouter.of(tester.element(find.byType(Navigator))).go(screen.route);
        if (screen.id == 'S01') {
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 50));
        } else {
          await tester.pumpAndSettle();
        }
        tester.view.viewInsets = const FakeViewPadding(bottom: 280);
        addTearDown(tester.view.resetViewInsets);
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(find.byType(screen.page), findsOneWidget);
        expect(
          Directionality.of(tester.element(find.byType(Navigator))),
          locale.languageCode == 'ar' ? TextDirection.rtl : TextDirection.ltr,
        );
        final expected = locale.languageCode == 'ar' ? screen.ar : screen.en;
        if (expected != null) {
          expect(find.text(expected), findsWidgets);
        }
      });
    }
  }
}
