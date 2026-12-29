import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/org_models.dart';
import '../../domain/organization_repository.dart';

class OrganizationState {
  const OrganizationState({
    this.branches = const [],
    this.error,
    this.loading = true,
  });
  final List<BranchSummary> branches;
  final Object? error;
  final bool loading;
}

class OrganizationCubit extends Cubit<OrganizationState> {
  OrganizationCubit({required this.repository, required this.companyId})
    : super(const OrganizationState());

  final OrganizationRepository repository;
  final String companyId;
  int _seq = 0;

  Future<void> load() async {
    final op = ++_seq;
    try {
      final branches = await repository.listBranches(companyId);
      if (isClosed || op != _seq) {
        return;
      }
      emit(OrganizationState(branches: branches, loading: false));
    } catch (error) {
      if (isClosed || op != _seq) {
        return;
      }
      emit(OrganizationState(error: error, loading: false));
    }
  }
}
