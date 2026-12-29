enum FailureKind {
  config,
  network,
  offline,
  unauthorized,
  conflict,
  validation,
  unknownOutcome,
  server,
}

class AppFailure implements Exception {
  const AppFailure(
    this.kind,
    this.message, {
    this.code,
    this.distanceM,
    this.allowedRadiusM,
    this.retryAfterSeconds,
  });

  final FailureKind kind;
  final String message;
  final String? code;
  final double? distanceM;
  final int? allowedRadiusM;
  final int? retryAfterSeconds;

  bool get isUnknownOutcome => kind == FailureKind.unknownOutcome;

  @override
  String toString() => 'AppFailure($kind, $code, $message)';
}

class ConfigFailure extends AppFailure {
  const ConfigFailure()
    : super(
        FailureKind.config,
        'Supabase is not configured. Provide SUPABASE_URL and SUPABASE_ANON_KEY.',
        code: 'config_missing',
      );
}
