import 'package:dawam/features/auth/domain/session_models.dart';
import 'package:dawam/features/auth/presentation/bloc/session_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fakes.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Future<SessionBloc> started({ManagerIdentity? user}) async {
    final auth = FakeAuthRepository()..user = user;
    final bloc = SessionBloc(
      authRepository: auth,
      biometricGateway: FakeBiometricGateway(),
    )..add(const SessionStarted());
    await bloc.stream.firstWhere((state) => !state.busy);
    return bloc;
  }

  test('restored confirmed session stays locked', () async {
    final bloc = await started(
      user: const ManagerIdentity(
        userId: 'u1',
        email: 'manager@example.test',
        emailConfirmed: true,
      ),
    );
    expect(bloc.state.status, AuthStatus.locked);
    await bloc.close();
  });

  test('branch links never restore a manager session', () async {
    final bloc = await started();
    bloc.add(SessionLinkReceived(Uri.parse('dawam://branch?token=secret')));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(bloc.state.status, AuthStatus.unauthenticated);
    expect(bloc.state.identity, isNull);
    await bloc.close();
  });

  test('auth callback without PKCE proof is rejected', () async {
    final bloc = await started();
    bloc.add(SessionLinkReceived(Uri.parse('dawam://auth/callback')));
    await bloc.stream.firstWhere(
      (state) => state.errorMessage == 'invalid_auth_link',
    );
    expect(bloc.state.status, AuthStatus.unauthenticated);
    await bloc.close();
  });

  test('auth callback path prefix is rejected', () async {
    final bloc = await started();
    bloc.add(
      SessionLinkReceived(Uri.parse('dawam://auth/callback-extra?code=pkce')),
    );
    await bloc.stream.firstWhere(
      (state) => state.errorMessage == 'invalid_auth_link',
    );
    expect(bloc.state.status, AuthStatus.unauthenticated);
    await bloc.close();
  });

  test('callback code alone is not success when PKCE exchange fails', () async {
    final bloc = await started();
    bloc.expectCallback();
    bloc.add(
      SessionLinkReceived(Uri.parse('dawam://auth/callback?code=expired')),
    );
    await bloc.stream.firstWhere((state) => state.errorMessage != null);
    expect(bloc.state.status, AuthStatus.unauthenticated);
    expect(bloc.state.identity, isNull);
    await bloc.close();
  });

  test('unrelated callback without a pending operation is rejected', () async {
    final bloc = await started();
    bloc.add(
      SessionLinkReceived(Uri.parse('dawam://auth/callback?code=pkce-code')),
    );
    await bloc.stream.firstWhere(
      (state) => state.errorMessage == 'invalid_auth_link',
    );
    expect(bloc.state.status, AuthStatus.unauthenticated);
    expect(bloc.state.identity, isNull);
    await bloc.close();
  });

  test('successful PKCE callback authenticates the pending manager', () async {
    final bloc = await started();
    bloc.expectCallback();
    bloc.add(
      SessionLinkReceived(Uri.parse('dawam://auth/callback?code=pkce-code')),
    );
    await bloc.stream.firstWhere(
      (state) => state.status == AuthStatus.authenticated,
    );
    expect(bloc.state.identity?.emailConfirmed, isTrue);
    await bloc.close();
  });

  test('recovery callback with a code enters recovering once', () async {
    final auth = FakeAuthRepository();
    final bloc = SessionBloc(
      authRepository: auth,
      biometricGateway: FakeBiometricGateway(),
    )..add(const SessionStarted());
    await bloc.stream.firstWhere((state) => !state.busy);
    bloc.expectRecovery();
    final uri = Uri.parse('dawam://auth/recovery?code=pkce-code');
    bloc.add(SessionLinkReceived(uri));
    await bloc.stream.firstWhere(
      (state) => state.status == AuthStatus.recovering,
    );
    bloc.add(SessionLinkReceived(uri));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(bloc.state.status, AuthStatus.recovering);
    await bloc.close();
  });
}
