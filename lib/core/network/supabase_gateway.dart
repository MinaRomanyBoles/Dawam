import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_config.dart';
import 'app_failure.dart';

class SupabaseGateway {
  SupabaseGateway(this.config);

  final AppConfig config;
  bool _initialized = false;

  bool get isReady => _initialized && config.isConfigured;

  Future<void> initialize() async {
    if (!config.isConfigured) {
      return;
    }
    if (_initialized) {
      return;
    }
    try {
      await Supabase.initialize(
        url: config.supabaseUrl,
        publishableKey: config.supabaseAnonKey,
        authOptions: const FlutterAuthClientOptions(
          authFlowType: AuthFlowType.pkce,
        ),
      ).timeout(const Duration(seconds: 12));
      _initialized = true;
    } catch (_) {
      _initialized = false;
    }
  }

  SupabaseClient requireClient() {
    if (!config.isConfigured || !_initialized) {
      throw const ConfigFailure();
    }
    return Supabase.instance.client;
  }
}
