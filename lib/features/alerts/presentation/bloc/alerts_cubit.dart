import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/alert_models.dart';
import '../../domain/alerts_repository.dart';

class AlertsState {
  const AlertsState({this.items = const [], this.error, this.loading = true});
  final List<AlertItem> items;
  final Object? error;
  final bool loading;
}

class AlertsCubit extends Cubit<AlertsState> {
  AlertsCubit({required this.repository, required this.companyId})
    : super(const AlertsState());

  final AlertsRepository repository;
  final String companyId;
  int _seq = 0;

  Future<void> load() async {
    final op = ++_seq;
    try {
      final items = await repository.list(companyId);
      if (isClosed || op != _seq) {
        return;
      }
      emit(AlertsState(items: items, loading: false));
    } catch (error) {
      if (isClosed || op != _seq) {
        return;
      }
      emit(AlertsState(error: error, loading: false));
    }
  }
}
