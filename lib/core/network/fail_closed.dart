import 'dart:async';

import 'app_failure.dart';
import 'supabase_gateway.dart';

/// Bound every RPC so a hung transport cannot leave the UI spinning.
Duration failClosedRequestTimeout = const Duration(seconds: 12);

mixin FailClosed {
  SupabaseGateway get gateway;

  T closed<T>(T Function() run) {
    if (!gateway.isReady) {
      throw const ConfigFailure();
    }
    return run();
  }

  Future<T> closedAsync<T>(Future<T> Function() run) async {
    if (!gateway.isReady) {
      throw const ConfigFailure();
    }
    try {
      return await run().timeout(failClosedRequestTimeout);
    } on AppFailure {
      rethrow;
    } catch (error) {
      if (isUncertainTransport(error)) {
        throw const AppFailure(
          FailureKind.unknownOutcome,
          'The server response was not received.',
          code: 'unknown_outcome',
        );
      }
      throw AppFailure(FailureKind.server, error.toString());
    }
  }
}

bool isUncertainTransport(Object error) {
  if (error is AppFailure) {
    return error.isUnknownOutcome || error.kind == FailureKind.network;
  }
  final text = error.toString().toLowerCase();
  return text.contains('socket') ||
      text.contains('network') ||
      text.contains('failed host lookup') ||
      text.contains('timed out') ||
      text.contains('timeout') ||
      text.contains('connection closed') ||
      text.contains('connection reset') ||
      text.contains('connection refused') ||
      text.contains('connection abort') ||
      text.contains('broken pipe') ||
      text.contains('clientexception') ||
      text.contains('httpexception') ||
      text.contains('handshake') ||
      text.contains('failed to fetch') ||
      text.contains('xmlhttprequest') ||
      text.contains('functionsfetchexception') ||
      text.contains('status: 0');
}
