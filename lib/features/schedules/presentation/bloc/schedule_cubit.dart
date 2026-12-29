import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../employees/domain/employee_models.dart';
import '../../../employees/domain/employee_repository.dart';
import '../../../organizations/domain/org_models.dart';
import '../../../organizations/domain/organization_repository.dart';
import '../../../../core/network/app_failure.dart';
import '../../domain/schedule_models.dart';
import '../../domain/schedule_repository.dart';

class ScheduleState {
  const ScheduleState({
    this.summary,
    this.error,
    this.loading = true,
    this.branches = const [],
    this.employees = const [],
  });
  final ScheduleSummary? summary;
  final Object? error;
  final bool loading;
  final List<BranchSummary> branches;
  final List<EmployeeSummary> employees;
}

class ScheduleCubit extends Cubit<ScheduleState> {
  ScheduleCubit({
    required this.repository,
    required this.companyId,
    this.organizationRepository,
    this.employeeRepository,
  }) : super(const ScheduleState());

  final ScheduleRepository repository;
  final OrganizationRepository? organizationRepository;
  final EmployeeRepository? employeeRepository;
  final String companyId;
  int _seq = 0;

  Future<void> loadScopes() async {
    final org = organizationRepository;
    final employeesRepo = employeeRepository;
    if (org == null && employeesRepo == null) {
      return;
    }
    try {
      final branches = org == null
          ? state.branches
          : await org.listBranches(companyId);
      final employees = employeesRepo == null
          ? state.employees
          : await employeesRepo.list(companyId);
      if (isClosed) {
        return;
      }
      emit(
        ScheduleState(
          summary: state.summary,
          error: state.error,
          loading: state.loading,
          branches: branches,
          employees: employees,
        ),
      );
    } catch (error) {
      if (isClosed) {
        return;
      }
      emit(
        ScheduleState(
          summary: state.summary,
          error: error,
          loading: false,
          branches: state.branches,
          employees: state.employees,
        ),
      );
    }
  }

  Future<ScheduleSummary?> load({String? branchId, String? employeeId}) async {
    final op = ++_seq;
    emit(
      ScheduleState(
        loading: true,
        branches: state.branches,
        employees: state.employees,
      ),
    );
    try {
      final summary = await repository.load(
        companyId,
        branchId: branchId,
        employeeId: employeeId,
      );
      if (isClosed || op != _seq) {
        return null;
      }
      emit(
        ScheduleState(
          summary: summary,
          loading: false,
          branches: state.branches,
          employees: state.employees,
        ),
      );
      return summary;
    } catch (error) {
      if (isClosed || op != _seq) {
        return null;
      }
      emit(
        ScheduleState(
          error: error,
          loading: false,
          branches: state.branches,
          employees: state.employees,
        ),
      );
      return null;
    }
  }

  Future<void> saveSchedule({
    required String startHm,
    required String endHm,
    required DateTime effectiveOn,
    String? branchId,
    String? employeeId,
    Map<String, Map<String, String>?>? weekPattern,
  }) {
    final scopedEmployee = employeeId?.trim();
    final scopedBranch = branchId?.trim();
    if (employeeId != null &&
        (scopedEmployee == null || scopedEmployee.isEmpty)) {
      throw const AppFailure(
        FailureKind.validation,
        'Select at least one employee.',
        code: 'employee_required',
      );
    }
    if (branchId != null && (scopedBranch == null || scopedBranch.isEmpty)) {
      throw const AppFailure(
        FailureKind.validation,
        'Select a valid branch.',
        code: 'branch_required',
      );
    }
    return repository.saveSchedule(
      companyId: companyId,
      startHm: startHm,
      endHm: endHm,
      effectiveOn: effectiveOn,
      branchId: scopedBranch,
      employeeId: scopedEmployee,
      weekPattern: weekPattern,
    );
  }

  Future<void> saveSchedulesBulk({
    required List<String> employeeIds,
    required String startHm,
    required String endHm,
    required DateTime effectiveOn,
    Map<String, Map<String, String>?>? weekPattern,
  }) {
    final ids = [
      for (final id in employeeIds)
        if (id.trim().isNotEmpty) id.trim(),
    ];
    if (ids.isEmpty) {
      throw const AppFailure(
        FailureKind.validation,
        'Select at least one employee.',
        code: 'employee_required',
      );
    }
    return repository.saveSchedulesBulk(
      companyId: companyId,
      employeeIds: ids,
      startHm: startHm,
      endHm: endHm,
      effectiveOn: effectiveOn,
      weekPattern: weekPattern,
    );
  }

  Future<String?> saveException({
    required ScheduleException exception,
    required bool resolveConflict,
  }) {
    final employeeId = exception.employeeId?.trim();
    final branchId = exception.branchId?.trim();
    if (exception.employeeId != null &&
        (employeeId == null || employeeId.isEmpty)) {
      throw const AppFailure(
        FailureKind.validation,
        'Select at least one employee.',
        code: 'employee_required',
      );
    }
    if (exception.branchId != null && (branchId == null || branchId.isEmpty)) {
      throw const AppFailure(
        FailureKind.validation,
        'Select a valid branch.',
        code: 'branch_required',
      );
    }
    return repository.saveException(
      companyId: companyId,
      exception: ScheduleException(
        employeeName: exception.employeeName,
        kind: exception.kind,
        from: exception.from,
        to: exception.to,
        employeeId: employeeId,
        branchId: branchId,
        shiftOverride: exception.shiftOverride,
      ),
      resolveConflict: resolveConflict,
    );
  }

  Future<void> saveExceptionsBulk({
    required List<String> employeeIds,
    required ScheduleException exception,
    required bool resolveConflict,
  }) {
    final ids = [
      for (final id in employeeIds)
        if (id.trim().isNotEmpty) id.trim(),
    ];
    if (ids.isEmpty) {
      throw const AppFailure(
        FailureKind.validation,
        'Select at least one employee.',
        code: 'employee_required',
      );
    }
    return repository.saveExceptionsBulk(
      companyId: companyId,
      employeeIds: ids,
      exception: exception,
      resolveConflict: resolveConflict,
    );
  }
}
