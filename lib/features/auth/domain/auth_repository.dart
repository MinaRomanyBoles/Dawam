import 'session_models.dart';

abstract class AuthRepository {
  Future<ManagerIdentity?> currentUser();
  Future<ManagerIdentity> signIn({
    required String email,
    required String password,
  });
  Future<void> register({
    required String fullName,
    required String email,
    required String password,
  });
  Future<void> resendVerification(String email);
  Future<void> sendRecovery(String email);
  Future<void> signInWithGoogle();
  Future<void> linkGoogle();
  Future<void> handleAuthCallback(Uri uri);
  Future<void> handleRecoveryCallback(Uri uri);
  Future<void> updatePassword(String password);
  Future<void> signOut();
}
