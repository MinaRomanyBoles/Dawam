import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../organizations/domain/org_models.dart';
import '../../../organizations/domain/organization_repository.dart';
import '../../../reviews/domain/review_models.dart';
import '../../../reviews/domain/review_repository.dart';
import '../../domain/employee_models.dart';
import '../../domain/employee_repository.dart';

class EmployeesState {
  const EmployeesState({
    this.employees = const [],
    this.employee,
    this.branches = const [],
    this.departments = const [],
    this.preview,
    this.imported = const [],
    this.recordedMinutes = 0,
    this.presentDays = 0,
    this.lateMinutes = 0,
    this.history = const [],
    this.error,
    this.loading = true,
    this.busy = false,
  });

  final List<EmployeeSummary> employees;
  final EmployeeSummary? employee;
  final List<BranchSummary> branches;
  final List<DepartmentSummary> departments;
  final ImportPreview? preview;
  final List<ImportedEmployee> imported;
  final int recordedMinutes;
  final int presentDays;
  final int lateMinutes;
  final List<ReviewDetail> history;
  final Object? error;
  final bool loading;
  final bool busy;
}

class EmployeesCubit extends Cubit<EmployeesState> {
  EmployeesCubit({
    required this.repository,
    required this.companyId,
    this.reviewRepository,
    this.organizationRepository,
  }) : super(const EmployeesState());

  final EmployeeRepository repository;
  final ReviewRepository? reviewRepository;
  final OrganizationRepository? organizationRepository;
  final String companyId;
  int _seq = 0;

  Future<void> list({String query = ''}) async {
    final op = ++_seq;
    try {
      final employees = await repository.list(companyId, query: query);
      if (isClosed || op != _seq) {
        return;
      }
      emit(EmployeesState(employees: employees, loading: false));
    } catch (error) {
      if (isClosed || op != _seq) {
        return;
      }
      emit(EmployeesState(error: error, loading: false));
    }
  }

  Future<void> loadProfile(String employeeId) async {
    final op = ++_seq;
    try {
      final employee = await repository.getById(companyId, employeeId);
      final reviews = reviewRepository;
      final summary = reviews == null
          ? null
          : await reviews.monthSummary(companyId, employeeId);
      final history = reviews == null
          ? const <ReviewDetail>[]
          : await reviews.listHistory(companyId, employeeId);
      if (isClosed || op != _seq) {
        return;
      }
      emit(
        EmployeesState(
          employee: employee,
          recordedMinutes: summary?.recordedMinutes ?? 0,
          presentDays: summary?.presentDays ?? 0,
          lateMinutes: summary?.lateMinutes ?? 0,
          history: history,
          loading: false,
        ),
      );
    } catch (error) {
      if (isClosed || op != _seq) {
        return;
      }
      emit(EmployeesState(error: error, loading: false));
    }
  }

  Future<void> loadFormCatalog() async {
    final org = organizationRepository;
    if (org == null) {
      emit(const EmployeesState(loading: false));
      return;
    }
    final op = ++_seq;
    try {
      final branches = await org.listBranches(companyId);
      final departments = await org.listDepartments(companyId);
      if (isClosed || op != _seq) {
        return;
      }
      emit(
        EmployeesState(
          branches: branches,
          departments: departments,
          loading: false,
        ),
      );
    } catch (error) {
      if (isClosed || op != _seq) {
        return;
      }
      emit(EmployeesState(error: error, loading: false));
    }
  }

  Future<void> loadManage(String employeeId) async {
    final org = organizationRepository;
    final op = ++_seq;
    try {
      final employee = await repository.getById(companyId, employeeId);
      final branches = org == null
          ? const <BranchSummary>[]
          : await org.listBranches(companyId);
      if (isClosed || op != _seq) {
        return;
      }
      emit(
        EmployeesState(employee: employee, branches: branches, loading: false),
      );
    } catch (error) {
      if (isClosed || op != _seq) {
        return;
      }
      emit(EmployeesState(error: error, loading: false));
    }
  }

  Future<CreatedEmployee> create({
    required String name,
    required String branchId,
    String? departmentId,
    required DateTime hireDate,
  }) {
    return repository.create(
      companyId: companyId,
      name: name,
      branchId: branchId,
      departmentId: departmentId,
      hireDate: hireDate,
    );
  }

  Future<ImportPreview> previewImport({
    required String fileName,
    required List<int> bytes,
    String? defaultBranchId,
  }) {
    return repository.previewImport(
      companyId: companyId,
      fileName: fileName,
      bytes: bytes,
      defaultBranchId: defaultBranchId,
    );
  }

  Future<List<ImportedEmployee>> commitImport({
    required String previewId,
    String? defaultBranchId,
  }) {
    return repository.commitImport(
      companyId: companyId,
      previewId: previewId,
      defaultBranchId: defaultBranchId,
    );
  }

  Future<String> resetPin(String employeeId) {
    return repository.resetPin(companyId, employeeId);
  }

  Future<void> transfer({
    required String employeeId,
    required String branchId,
    required DateTime effectiveOn,
  }) {
    return repository.transfer(
      companyId: companyId,
      employeeId: employeeId,
      branchId: branchId,
      effectiveOn: effectiveOn,
    );
  }

  Future<void> terminate(String employeeId) {
    return repository.terminate(companyId, employeeId);
  }

  Future<void> rehire(String employeeId, String branchId) {
    return repository.rehire(companyId, employeeId, branchId);
  }
}
