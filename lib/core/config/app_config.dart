class AppConfig {
  const AppConfig({
    required this.supabaseUrl,
    required this.supabaseAnonKey,
    this.googleEnabled = false,
  });

  final String supabaseUrl;
  final String supabaseAnonKey;
  final bool googleEnabled;

  bool get isConfigured =>
      supabaseUrl.trim().isNotEmpty && supabaseAnonKey.trim().isNotEmpty;

  static AppConfig fromEnvironment() {
    const url = String.fromEnvironment('SUPABASE_URL');
    const key = String.fromEnvironment('SUPABASE_ANON_KEY');
    const google = bool.fromEnvironment('GOOGLE_AUTH_ENABLED');
    return const AppConfig(
      supabaseUrl: url,
      supabaseAnonKey: key,
      googleEnabled: google,
    );
  }
}
