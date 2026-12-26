import 'package:dawam/app/app.dart';
import 'package:dawam/core/design/aurora_widgets.dart';
import 'package:dawam/features/attendance/presentation/pages/offline_page.dart';
import 'package:dawam/features/attendance/presentation/pages/punch_page.dart';
import 'package:dawam/features/attendance/presentation/pages/welcome_page.dart';
import 'package:dawam/features/auth/domain/session_models.dart';
import 'package:dawam/features/auth/presentation/pages/lock_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../support/fakes.dart';

void main() {
  Future<void> pumpApp(WidgetTester tester, Locale locale) async {
    await tester.pumpWidget(
      DawamApp(dependencies: fakeDependencies(), locale: locale),
    );
    await tester.pumpAndSettle();
  }

  for (final locale in const [Locale('en'), Locale('ar')]) {
    testWidgets('welcome ${locale.languageCode}', (tester) async {
      await pumpApp(tester, locale);
      expect(find.byType(WelcomePage), findsOneWidget);
    });

    testWidgets('punch ${locale.languageCode}', (tester) async {
      await pumpApp(tester, locale);
      await tester.tap(find.byType(PrimaryButton).first);
      await tester.pumpAndSettle();
      expect(find.byType(PunchPage), findsOneWidget);
      expect(
        find.text(locale.languageCode == 'ar' ? 'إلغاء' : 'Cancel'),
        findsOneWidget,
      );
      expect(
        find.text(locale.languageCode == 'ar' ? 'مسح رمز QR' : 'Scan QR'),
        findsWidgets,
      );
    });

    testWidgets('lock ${locale.languageCode}', (tester) async {
      final auth = FakeAuthRepository()
        ..user = const ManagerIdentity(
          userId: 'u1',
          email: 'manager@example.com',
          emailConfirmed: true,
        );
      await tester.pumpWidget(
        DawamApp(
          dependencies: fakeDependencies(auth: auth),
          locale: locale,
        ),
      );
      await tester.pumpAndSettle();
      await unlockRestoredManager(tester);
      final router = GoRouter.of(tester.element(find.byType(Navigator)));
      router.go('/manager/companies');
      await tester.pumpAndSettle();
      expect(
        find.text(locale.languageCode == 'ar' ? 'تسجيل الخروج' : 'Sign out'),
        findsOneWidget,
      );
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.byType(ManagerLockPage), findsOneWidget);
      expect(
        find.text(locale.languageCode == 'ar' ? 'التطبيق مقفل' : 'App locked'),
        findsOneWidget,
      );
    });
  }

  testWidgets('offline page English', (tester) async {
    final connectivity = FakeConnectivity(onlineValue: false);
    await tester.pumpWidget(
      DawamApp(
        dependencies: fakeDependencies(connectivity: connectivity),
        locale: const Locale('en'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(OfflinePage), findsOneWidget);
    expect(find.text("You're offline"), findsOneWidget);
  });

  testWidgets('offline page Arabic', (tester) async {
    final connectivity = FakeConnectivity(onlineValue: false);
    await tester.pumpWidget(
      DawamApp(
        dependencies: fakeDependencies(connectivity: connectivity),
        locale: const Locale('ar'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(OfflinePage), findsOneWidget);
    expect(find.text('لا يوجد اتصال بالإنترنت'), findsOneWidget);
  });
}
