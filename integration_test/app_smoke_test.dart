import 'package:dawam/app/app.dart';
import 'package:dawam/app/di.dart';
import 'package:dawam/features/attendance/presentation/pages/welcome_page.dart';
import 'package:dawam/features/auth/presentation/pages/sign_in_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('cold start stays on the employee welcome path', (tester) async {
    final dependencies = AppDependencies.production();
    await dependencies.gateway.initialize();
    await tester.pumpWidget(DawamApp(dependencies: dependencies));
    await tester.pumpAndSettle(const Duration(seconds: 3));

    expect(find.byType(WelcomePage), findsOneWidget);
    expect(find.byType(ManagerSignInPage), findsNothing);
    expect(find.textContaining('manager'), findsNothing);
  });
}
