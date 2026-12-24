import 'package:dawam/app/app.dart';
import 'package:dawam/features/auth/domain/session_models.dart';
import 'package:dawam/features/auth/presentation/bloc/session_bloc.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('manager session locks immediately on background', (
    tester,
  ) async {
    final auth = FakeAuthRepository()
      ..user = const ManagerIdentity(
        userId: 'u1',
        email: 'manager@example.com',
        emailConfirmed: true,
      );
    await tester.pumpWidget(
      DawamApp(
        dependencies: fakeDependencies(auth: auth),
        locale: const Locale('en'),
      ),
    );
    await tester.pumpAndSettle();

    final bloc = tester.element(find.byType(MaterialApp)).read<SessionBloc>();
    expect(bloc.state.status, AuthStatus.locked);
    await unlockRestoredManager(tester);
    expect(bloc.state.status, AuthStatus.authenticated);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(bloc.state.status, AuthStatus.locked);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
  });
}
