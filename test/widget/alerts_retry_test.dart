import 'package:dawam/app/app.dart';
import 'package:dawam/features/alerts/domain/alert_models.dart';
import 'package:dawam/features/alerts/domain/alerts_repository.dart';
import 'package:dawam/features/auth/domain/session_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../support/fakes.dart';

class _RetryAlertsRepository implements AlertsRepository {
  int calls = 0;

  @override
  Future<List<AlertItem>> list(String companyId) async {
    calls++;
    if (calls == 1) {
      throw StateError('temporary network failure');
    }
    return const [
      AlertItem(
        id: 'a1',
        title: 'Review required',
        detail: 'A record needs attention',
        kind: 'review',
      ),
    ];
  }
}

void main() {
  testWidgets(
    'alerts retry sends a fresh request after a loading error',
    (tester) async {
      final repository = _RetryAlertsRepository();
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
            alertsRepository: repository,
          ),
          locale: const Locale('en'),
        ),
      );
      await tester.pumpAndSettle();
      await unlockRestoredManager(tester);

      final navigatorContext = tester.element(find.byType(Navigator));
      GoRouter.of(navigatorContext).go('/manager/c1/alerts');
      await tester.pumpAndSettle();

      expect(repository.calls, 1);
      expect(find.text('temporary network failure'), findsNothing);
      expect(find.text('Retry'), findsOneWidget);

      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(repository.calls, 2);
      expect(find.text('Review required'), findsOneWidget);
    },
  );
}
