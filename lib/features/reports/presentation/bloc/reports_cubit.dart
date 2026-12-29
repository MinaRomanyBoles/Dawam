import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/company_flow_coordinator.dart';
import '../../../employees/domain/employee_models.dart';
import '../../../employees/domain/employee_repository.dart';
import '../../../organizations/domain/org_models.dart';
import '../../../organizations/domain/organization_repository.dart';
import '../../domain/report_models.dart';
import '../../domain/report_repository.dart';

class ReportsState {
  const ReportsState({
    this.last,
    this.error,
    this.loading = true,
    this.refreshing = false,
    this.refreshError,
    this.branches = const [],
    this.departments = const [],
    this.employees = const [],
  });

  final ReportRun? last;
  final Object? error;
  final bool loading;
  final bool refreshing;
  final String? refreshError;
  final List<BranchSummary> branches;
  final List<DepartmentSummary> departments;
  final List<EmployeeSummary> employees;
}

class ReportsCubit extends Cubit<ReportsState> {
  ReportsCubit({
    required this.repository,
    required this.coordinator,
    required this.companyId,
    this.organizationRepository,
    this.employeeRepository,
  }) : super(const ReportsState());

  final ReportRepository repository;
  final OrganizationRepository? organizationRepository;
  final EmployeeRepository? employeeRepository;
  final CompanyFlowCoordinator coordinator;
  final String companyId;
  int _seq = 0;

  Future<void> loadScopes() async {
    final org = organizationRepository;
    final employeesRepo = employeeRepository;
    if (org == null || employeesRepo == null) {
      return;
    }
    try {
      final branches = await org.listBranches(companyId);
      final departments = await org.listDepartments(companyId);
      final employees = await employeesRepo.list(companyId);
      if (isClosed) {
        return;
      }
      emit(
        ReportsState(
          last: state.last,
          error: state.error,
          loading: state.loading,
          refreshing: state.refreshing,
          refreshError: state.refreshError,
          branches: branches,
          departments: departments,
          employees: employees,
        ),
      );
    } catch (error) {
      if (isClosed) {
        return;
      }
      emit(
        ReportsState(
          last: state.last,
          error: error,
          loading: false,
          branches: state.branches,
          departments: state.departments,
          employees: state.employees,
        ),
      );
    }
  }

  Future<ReportRun?> loadLast(ReportFilters filters) async {
    final started = coordinator.generation;
    final op = ++_seq;
    try {
      final last = await repository.readLast(companyId, filters);
      if (isClosed ||
          op != _seq ||
          coordinator.acceptIfCurrent(
                companyId: companyId,
                startedGeneration: started,
                value: true,
              ) ==
              null) {
        return null;
      }
      emit(
        ReportsState(
          last: last,
          loading: false,
          branches: state.branches,
          departments: state.departments,
          employees: state.employees,
        ),
      );
      return last;
    } catch (error) {
      if (isClosed || op != _seq) {
        return null;
      }
      emit(
        ReportsState(
          error: error,
          loading: false,
          branches: state.branches,
          departments: state.departments,
          employees: state.employees,
        ),
      );
      return null;
    }
  }

  Future<ReportRun?> refresh(ReportFilters filters) async {
    final started = coordinator.generation;
    final op = ++_seq;
    emit(
      ReportsState(
        last: state.last,
        loading: false,
        refreshing: true,
        branches: state.branches,
        departments: state.departments,
        employees: state.employees,
      ),
    );
    try {
      final run = await repository.refresh(companyId, filters);
      final accepted = coordinator.acceptIfCurrent(
        companyId: companyId,
        startedGeneration: started,
        value: run,
      );
      if (isClosed || op != _seq || accepted == null) {
        return null;
      }
      emit(
        ReportsState(
          last: accepted,
          loading: false,
          branches: state.branches,
          departments: state.departments,
          employees: state.employees,
        ),
      );
      return accepted;
    } catch (_) {
      if (isClosed || op != _seq) {
        return null;
      }
      emit(
        ReportsState(
          last: state.last,
          loading: false,
          refreshError: 'refresh_failed',
          branches: state.branches,
          departments: state.departments,
          employees: state.employees,
        ),
      );
      return null;
    }
  }

  Future<ReportRun?> readRun(String runId, ReportFilters filters) {
    return repository.readRun(companyId, runId, filters);
  }

  Future<String> exportCsv(String runId, ReportFilters filters) {
    return repository.exportCsv(companyId, runId, filters: filters);
  }
}
