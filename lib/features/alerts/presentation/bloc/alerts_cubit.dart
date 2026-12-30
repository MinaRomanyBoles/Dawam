import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../organizations/domain/org_models.dart';
import '../../../organizations/domain/organization_repository.dart';
import '../../domain/alert_models.dart';
import '../../domain/alerts_repository.dart';

class AlertsState {
  const AlertsState({
    this.items = const [],
    this.error,
    this.loading = true,
    this.branchId,
    this.branches = const [],
  });
  final List<AlertItem> items;
  final Object? error;
  final bool loading;
  final String? branchId;
  final List<BranchSummary> branches;
}

class AlertsCubit extends Cubit<AlertsState> {
  AlertsCubit({
    required this.repository,
    required this.companyId,
    this.organizationRepository,
  }) : super(const AlertsState());

  final AlertsRepository repository;
  final OrganizationRepository? organizationRepository;
  final String companyId;
  int _seq = 0;

  Future<void> load({String? branchId}) async {
    final op = ++_seq;
    try {
      final branches = organizationRepository == null
          ? state.branches
          : await organizationRepository!.listBranches(companyId);
      final items = await repository.list(companyId, branchId: branchId);
      if (isClosed || op != _seq) {
        return;
      }
      emit(
        AlertsState(
          items: items,
          loading: false,
          branchId: branchId,
          branches: branches,
        ),
      );
    } catch (error) {
      if (isClosed || op != _seq) {
        return;
      }
      emit(
        AlertsState(
          error: error,
          loading: false,
          branchId: branchId,
          branches: state.branches,
        ),
      );
    }
  }
}
