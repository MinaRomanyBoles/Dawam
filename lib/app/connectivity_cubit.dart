import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../core/network/connectivity_monitor.dart';

class ConnectivityCubit extends Cubit<bool> {
  ConnectivityCubit(this._monitor) : super(true) {
    _sub = _monitor.online.listen(emit);
    _monitor.isOnline().then(emit);
  }

  final ConnectivityMonitor _monitor;
  StreamSubscription<bool>? _sub;

  Future<void> refresh() async {
    emit(await _monitor.isOnline());
  }

  @override
  Future<void> close() {
    _sub?.cancel();
    return super.close();
  }
}
