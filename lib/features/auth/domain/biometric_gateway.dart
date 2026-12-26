abstract class BiometricGateway {
  Future<bool> canCheck();
  Future<bool> authenticate({required String reason});
}
