import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/network/app_failure.dart';
import '../../../core/network/fail_closed.dart';
import '../../../core/network/supabase_gateway.dart';
import '../domain/auth_repository.dart';
import '../domain/session_models.dart';

class SupabaseAuthRepository with FailClosed implements AuthRepository {
  SupabaseAuthRepository(this.gateway);

  @override
  final SupabaseGateway gateway;

  @override
  Future<ManagerIdentity?> currentUser() {
    return closedAsync(() async {
      final user = gateway.requireClient().auth.currentUser;
      if (user == null) {
        return null;
      }
      return _map(user);
    });
  }

  @override
  Future<ManagerIdentity> signIn({
    required String email,
    required String password,
  }) {
    return closedAsync(() async {
      final response = await gateway.requireClient().auth.signInWithPassword(
        email: email,
        password: password,
      );
      final user = response.user;
      if (user == null) {
        throw const AppFailure(FailureKind.unauthorized, 'Sign-in failed.');
      }
      return _map(user);
    });
  }

  @override
  Future<void> register({
    required String fullName,
    required String email,
    required String password,
  }) {
    return closedAsync(() async {
      await gateway.requireClient().auth.signUp(
        email: email,
        password: password,
        data: {'full_name': fullName},
        emailRedirectTo: 'dawam://auth/callback',
      );
    });
  }

  @override
  Future<void> resendVerification(String email) {
    return closedAsync(() async {
      await gateway.requireClient().auth.resend(
        type: OtpType.signup,
        email: email,
      );
    });
  }

  @override
  Future<void> sendRecovery(String email) {
    return closedAsync(() async {
      await gateway.requireClient().auth.resetPasswordForEmail(
        email,
        redirectTo: 'dawam://auth/recovery',
      );
    });
  }

  @override
  Future<void> signInWithGoogle() {
    return closedAsync(() async {
      await gateway.requireClient().auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: 'dawam://auth/callback',
        authScreenLaunchMode: LaunchMode.externalApplication,
      );
    });
  }

  @override
  Future<void> linkGoogle() {
    return closedAsync(() async {
      await gateway.requireClient().auth.linkIdentity(
        OAuthProvider.google,
        redirectTo: 'dawam://auth/callback',
        authScreenLaunchMode: LaunchMode.externalApplication,
      );
    });
  }

  @override
  Future<void> handleAuthCallback(Uri uri) {
    return closedAsync(() async {
      await gateway.requireClient().auth.getSessionFromUrl(uri);
    });
  }

  @override
  Future<void> handleRecoveryCallback(Uri uri) {
    return closedAsync(() async {
      await gateway.requireClient().auth.getSessionFromUrl(uri);
    });
  }

  @override
  Future<void> updatePassword(String password) {
    return closedAsync(() async {
      await gateway.requireClient().auth.updateUser(
        UserAttributes(password: password),
      );
    });
  }

  @override
  Future<void> signOut() {
    return closedAsync(() async {
      await gateway.requireClient().auth.signOut();
    });
  }

  ManagerIdentity _map(User user) {
    return ManagerIdentity(
      userId: user.id,
      email: user.email ?? '',
      fullName:
          (user.userMetadata?['full_name'] ??
                  user.userMetadata?['display_name'])
              as String?,
      emailConfirmed: user.emailConfirmedAt != null,
    );
  }
}
