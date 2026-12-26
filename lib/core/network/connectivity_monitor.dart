import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';

abstract class ConnectivityMonitor {
  Stream<bool> get online;
  Future<bool> isOnline();
}

class DeviceConnectivityMonitor implements ConnectivityMonitor {
  DeviceConnectivityMonitor({Connectivity? connectivity})
    : _connectivity = connectivity ?? Connectivity();

  final Connectivity _connectivity;

  @override
  Stream<bool> get online async* {
    yield await isOnline();
    yield* _connectivity.onConnectivityChanged.map(_hasNetwork);
  }

  @override
  Future<bool> isOnline() async {
    final result = await _connectivity.checkConnectivity();
    return _hasNetwork(result);
  }

  bool _hasNetwork(List<ConnectivityResult> results) {
    return results.any((item) => item != ConnectivityResult.none);
  }
}
