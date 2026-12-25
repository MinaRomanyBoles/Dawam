import 'package:dawam/app/app.dart';
import 'package:dawam/app/di.dart';
import 'package:dawam/features/attendance/presentation/pages/punch_page.dart';
import 'package:dawam/features/attendance/presentation/pages/punch_receipt_page.dart';
import 'package:dawam/features/attendance/presentation/pages/welcome_page.dart';
import 'package:dawam/features/auth/presentation/pages/sign_in_page.dart';
import 'package:dawam/features/sessions/presentation/pages/branch_link_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'cold branch link opens the employee path without a punch or manager UI',
    (tester) async {
      final dependencies = AppDependencies.production();
      await dependencies.gateway.initialize();
      await tester.pumpWidget(DawamApp(dependencies: dependencies));
      await tester.pump();
      final router = GoRouter.of(tester.element(find.byType(Navigator)));
      router.go('/branch?token=integration-cold-token');
      await tester.pumpAndSettle(const Duration(seconds: 3));

      expect(find.byType(ManagerSignInPage), findsNothing);
      expect(find.byType(PunchReceiptPage), findsNothing);
      expect(
        find.byType(BranchLinkPage).evaluate().isNotEmpty ||
            find.byType(PunchPage).evaluate().isNotEmpty,
        isTrue,
      );
    },
  );

  testWidgets('warm branch link after welcome stays on the employee path', (
    tester,
  ) async {
    final dependencies = AppDependencies.production();
    await dependencies.gateway.initialize();
    await tester.pumpWidget(DawamApp(dependencies: dependencies));
    await tester.pumpAndSettle(const Duration(seconds: 3));
    expect(find.byType(WelcomePage), findsOneWidget);

    GoRouter.of(
      tester.element(find.byType(Navigator)),
    ).go('/branch?token=integration-warm-token');
    await tester.pumpAndSettle(const Duration(seconds: 3));

    expect(find.byType(ManagerSignInPage), findsNothing);
    expect(find.byType(PunchReceiptPage), findsNothing);
  });
}
