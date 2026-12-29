import 'package:dawam/core/network/app_failure.dart';
import 'package:dawam/features/auth/domain/session_models.dart';
import 'package:dawam/features/auth/presentation/bloc/session_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fakes.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Future<SessionBloc> started() async {
    final bloc = SessionBloc(
      authRepository: FakeAuthRepository(),
      biometricGateway: FakeBiometricGateway(),
    )..add(const SessionStarted());
    await bloc.stream.firstWhere((state) => !state.busy);
    return bloc;
  }

  test('sign-in goes through SessionBloc and authenticates', () async {
    final bloc = await started();
    final pending = bloc.settleCommand();
    bloc.requestSignIn(
      email: 'manager@example.test',
      password: 'secret-password',
    );
    final next = await pending;
    expect(next.status, AuthStatus.authenticated);
    expect(next.identity?.email, 'manager@example.test');
    expect(next.toString(), isNot(contains('secret-password')));
    await bloc.close();
  });

  test('sign-in config failure stays on SessionBloc', () async {
    final auth = FakeAuthRepository()..nextFailure = const ConfigFailure();
    final bloc = SessionBloc(
      authRepository: auth,
      biometricGateway: FakeBiometricGateway(),
    )..add(const SessionStarted());
    await bloc.stream.firstWhere((state) => !state.busy);
    final pending = bloc.settleCommand();
    bloc.requestSignIn(
      email: 'manager@example.test',
      password: 'secret-password',
    );
    final next = await pending;
    expect(next.status, AuthStatus.unauthenticated);
    expect(next.errorMessage, 'config_missing');
    await bloc.close();
  });

  test('register leaves the manager awaiting verification', () async {
    final bloc = await started();
    final pending = bloc.settleCommand();
    bloc.requestRegister(
      fullName: 'Manager',
      email: 'new-manager@example.test',
      password: 'secret-password',
    );
    final next = await pending;
    expect(next.status, AuthStatus.awaitingVerification);
    expect(next.pendingEmail, 'new-manager@example.test');
    await bloc.close();
  });

  test('password recovery request stays unauthenticated', () async {
    final bloc = await started();
    final pending = bloc.settleCommand();
    bloc.requestRecovery('manager@example.test');
    final next = await pending;
    expect(next.status, AuthStatus.unauthenticated);
    expect(next.pendingEmail, 'manager@example.test');
    expect(next.errorMessage, isNull);
    await bloc.close();
  });
}
