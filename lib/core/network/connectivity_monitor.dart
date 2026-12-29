import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';

abstract class ConnectivityMonitor {
  Stream<bool> get online;
  Future<bool> isOnline();
}

class DeviceConnectivityMonitor implements ConnectivityMonitor {
  DeviceConnectivityMonitor({
    Connectivity? connectivity,
    this.healthUrl,
    this._probe,
  }) : _connectivity = connectivity ?? Connectivity();

  final Connectivity _connectivity;
  final String? healthUrl;
  final Future<bool> Function(Uri uri)? _probe;

  @override
  Stream<bool> get online async* {
    yield await isOnline();
    yield* _connectivity.onConnectivityChanged.asyncMap((_) => isOnline());
  }

  @override
  Future<bool> isOnline() async {
    final result = await _connectivity.checkConnectivity();
    if (!_hasNetwork(result)) {
      return false;
    }
    final url = healthUrl?.trim();
    if (url == null || url.isEmpty) {
      return true;
    }
    final uri = Uri.tryParse(url);
    if (uri == null) {
      return false;
    }
    try {
      final probe = _probe;
      if (probe != null) {
        return await probe(uri);
      }
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 4);
      final request = await client.getUrl(uri);
      final response = await request.close().timeout(
        const Duration(seconds: 4),
      );
      await response.drain<void>();
      client.close(force: true);
      return response.statusCode < 500;
    } catch (_) {
      return false;
    }
  }

  bool _hasNetwork(List<ConnectivityResult> results) {
    return results.any((item) => item != ConnectivityResult.none);
  }
}
