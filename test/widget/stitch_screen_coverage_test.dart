import 'package:dawam/app/app.dart';
import 'package:dawam/features/auth/domain/session_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../support/fakes.dart';

class _ScreenRef {
  const _ScreenRef(
    this.id,
    this.route, {
    this.manager = false,
    this.offline = false,
  });
  final String id;
  final String route;
  final bool manager;
  final bool offline;
}

const _screens = <_ScreenRef>[
  _ScreenRef('A01', '/'),
  _ScreenRef('A02', '/punch'),
  _ScreenRef('A03', '/punch/scan'),
  _ScreenRef('A04', '/punch/location'),
  _ScreenRef('A05', '/punch/receipt'),
  _ScreenRef('A06', '/punch?action=out'),
  _ScreenRef('A07', '/punch/receipt'),
  _ScreenRef('M01', '/auth/sign-in'),
  _ScreenRef('M02', '/manager/companies', manager: true),
  _ScreenRef('M03', '/manager/c1', manager: true),
  _ScreenRef('M04', '/manager/c1/employees', manager: true),
  _ScreenRef('M05', '/manager/c1/employees/e1', manager: true),
  _ScreenRef('M06', '/manager/c1/alerts', manager: true),
  _ScreenRef('M07', '/manager/c1/reviews/r1', manager: true),
  _ScreenRef('M08', '/manager/c1/reports', manager: true),
  _ScreenRef('M09', '/manager/c1/reports/result', manager: true),
  _ScreenRef('M10', '/manager/c1/more', manager: true),
  _ScreenRef('M11', '/manager/c1/periods', manager: true),
  _ScreenRef(
    'M12',
    '/manager/c1/periods/review?branchId=b1&month=2026-04',
    manager: true,
  ),
  _ScreenRef(
    'M13',
    '/manager/c1/periods/closed?branchId=b1&month=2026-04',
    manager: true,
  ),
  _ScreenRef('B01', '/manager/c1/org', manager: true),
  _ScreenRef('B02', '/manager/c1/branches/b1', manager: true),
  _ScreenRef('B03', '/manager/c1/schedules', manager: true),
  _ScreenRef('B04', '/manager/c1/exceptions', manager: true),
  _ScreenRef('B05', '/manager/c1/sessions/b1', manager: true),
  _ScreenRef('B06', '/manager/c1/sessions/b1/qr', manager: true),
  _ScreenRef('B07', '/manager/c1/employees/new', manager: true),
  _ScreenRef('B08', '/manager/c1/employees/import', manager: true),
  _ScreenRef('B09', '/manager/c1/employees/e1/manage', manager: true),
  _ScreenRef('B10', '/manager/c1/settings', manager: true),
  _ScreenRef('C01', '/auth/register'),
  _ScreenRef('C02', '/auth/verify'),
  _ScreenRef('C03', '/auth/company', manager: true),
  _ScreenRef('C04', '/auth/recovery'),
  _ScreenRef('C05', '/auth/lock', manager: true),
  _ScreenRef('S01', '/punch/verifying'),
  _ScreenRef('S02', '/manager/c1/reports/result', manager: true),
  _ScreenRef('S03', '/punch/outside'),
  _ScreenRef('S04', '/reconnect', offline: true),
  _ScreenRef('S05', '/punch/unknown'),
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
        expect(
          Directionality.of(tester.element(find.byType(Navigator))),
          locale.languageCode == 'ar' ? TextDirection.rtl : TextDirection.ltr,
        );
      });
    }
  }
}
