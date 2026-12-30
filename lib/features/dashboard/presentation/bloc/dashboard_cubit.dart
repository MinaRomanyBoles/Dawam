import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/company_flow_coordinator.dart';
import '../../domain/dashboard_models.dart';
import '../../domain/dashboard_repository.dart';

class DashboardState {
  const DashboardState({this.data, this.error, this.branchId});
  final DashboardSnapshot? data;
  final Object? error;
  final String? branchId;
}

class DashboardCubit extends Cubit<DashboardState> {
  DashboardCubit({
    required this.repository,
    required this.coordinator,
    required this.companyId,
  }) : super(const DashboardState());

  final DashboardRepository repository;
  final CompanyFlowCoordinator coordinator;
  final String companyId;
  int _seq = 0;

  Future<void> load({String? branchId}) async {
    final started = coordinator.generation;
    final op = ++_seq;
    try {
      final data = await repository.read(companyId, branchId: branchId);
      final accepted = coordinator.acceptIfCurrent(
        companyId: companyId,
        startedGeneration: started,
        value: data,
      );
      if (isClosed || op != _seq || accepted == null) {
        return;
      }
      emit(DashboardState(data: accepted, branchId: branchId));
    } catch (error) {
      if (isClosed || op != _seq) {
        return;
      }
      emit(DashboardState(error: error, branchId: branchId));
    }
  }
}
