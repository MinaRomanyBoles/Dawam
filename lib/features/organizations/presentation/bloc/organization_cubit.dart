import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/org_models.dart';
import '../../domain/organization_repository.dart';

class OrganizationState {
  const OrganizationState({
    this.companies = const [],
    this.branches = const [],
    this.departments = const [],
    this.branch,
    this.error,
    this.loading = true,
    this.busy = false,
  });

  final List<CompanySummary> companies;
  final List<BranchSummary> branches;
  final List<DepartmentSummary> departments;
  final BranchSummary? branch;
  final Object? error;
  final bool loading;
  final bool busy;
}

class OrganizationCubit extends Cubit<OrganizationState> {
  OrganizationCubit({required this.repository, this.companyId = ''})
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

  Future<void> loadCompanies() async {
    final op = ++_seq;
    try {
      final companies = await repository.listCompanies();
      if (isClosed || op != _seq) {
        return;
      }
      emit(OrganizationState(companies: companies, loading: false));
    } catch (error) {
      if (isClosed || op != _seq) {
        return;
      }
      emit(OrganizationState(error: error, loading: false));
    }
  }

  Future<void> loadCatalog() async {
    final op = ++_seq;
    try {
      final branches = await repository.listBranches(companyId);
      final departments = await repository.listDepartments(companyId);
      if (isClosed || op != _seq) {
        return;
      }
      emit(
        OrganizationState(
          branches: branches,
          departments: departments,
          loading: false,
        ),
      );
    } catch (error) {
      if (isClosed || op != _seq) {
        return;
      }
      emit(OrganizationState(error: error, loading: false));
    }
  }

  Future<void> loadBranch(String branchId) async {
    final op = ++_seq;
    try {
      final branches = await repository.listBranches(companyId);
      BranchSummary? matched;
      for (final branch in branches) {
        if (branch.id == branchId) {
          matched = branch;
          break;
        }
      }
      if (isClosed || op != _seq) {
        return;
      }
      if (matched == null) {
        emit(OrganizationState(error: 'branch_load_failed', loading: false));
        return;
      }
      emit(
        OrganizationState(branches: branches, branch: matched, loading: false),
      );
    } catch (error) {
      if (isClosed || op != _seq) {
        return;
      }
      emit(OrganizationState(error: error, loading: false));
    }
  }

  Future<CompanySummary> createCompany({
    required String name,
    String? firstBranch,
    int? firstBranchRadiusM,
    String? department,
  }) {
    return repository.createCompany(
      name: name,
      firstBranch: firstBranch,
      firstBranchRadiusM: firstBranchRadiusM,
      department: department,
    );
  }

  Future<void> saveBranch({
    String? branchId,
    required String name,
    double? latitude,
    double? longitude,
    int? verificationRadiusM,
    int? expectedVersion,
    List<String> departments = const [],
  }) {
    return repository.saveBranch(
      companyId: companyId,
      branchId: branchId,
      name: name,
      latitude: latitude,
      longitude: longitude,
      verificationRadiusM: verificationRadiusM,
      expectedVersion: expectedVersion,
      departments: departments,
    );
  }
}
