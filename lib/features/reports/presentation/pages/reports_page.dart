import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/company_flow_coordinator.dart';
import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/design/manager_nav.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/time/cairo_time.dart';
import '../../../employees/domain/employee_models.dart';
import '../../../employees/domain/employee_repository.dart';
import '../../../organizations/domain/org_models.dart';
import '../../../organizations/domain/organization_repository.dart';
import '../../domain/report_models.dart';
import '../../domain/report_repository.dart';
import '../bloc/reports_cubit.dart';

class ReportsPage extends StatefulWidget {
  const ReportsPage({super.key, required this.companyId});
  final String companyId;

  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  ReportFilters _filters = const ReportFilters();
  ReportRun? _last;
  String _lastKind = 'summary';
  Object? _error;
  bool _loading = true;
  bool _refreshing = false;
  String? _refreshError;
  int _opSeq = 0;
  final _from = TextEditingController();
  final _to = TextEditingController();
  String? _status;
  String? _branchId;
  String? _departmentId;
  String? _employeeId;
  List<BranchSummary> _branches = const [];
  List<DepartmentSummary> _departments = const [];
  List<EmployeeSummary> _employees = const [];
  String? _filterError;
  ReportsCubit? _cubit;

  @override
  void initState() {
    super.initState();
    _loadScopes();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _cubit ??= ReportsCubit(
      repository: context.read<ReportRepository>(),
      coordinator: context.read<CompanyFlowCoordinator>(),
      companyId: widget.companyId,
      organizationRepository: context.read<OrganizationRepository>(),
      employeeRepository: context.read<EmployeeRepository>(),
    );
    if (_branches.isEmpty && _employees.isEmpty) {
      _loadScopes();
    }
    if (_loading && _last == null && _error == null) {
      _loadLast();
    }
  }

  Future<void> _loadScopes() async {
    final cubit = _cubit;
    if (cubit == null) {
      return;
    }
    await cubit.loadScopes();
    if (!mounted || cubit != _cubit) {
      return;
    }
    setState(() {
      _branches = cubit.state.branches;
      _departments = cubit.state.departments;
      _employees = cubit.state.employees;
    });
  }

  @override
  void dispose() {
    _from.dispose();
    _to.dispose();
    _cubit?.close();
    super.dispose();
  }

  bool _validDate(String value) =>
      value.isEmpty || RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value);

  String _resultQuery(ReportRun run, String kind) {
    final saved = run.filters;
    final params = <String, String>{
      'runId': run.id,
      'kind': kind,
      if (saved['branch_id'] != null) 'branchId': saved['branch_id'].toString(),
      if (saved['department_id'] != null)
        'departmentId': saved['department_id'].toString(),
      if (saved['employee_id'] != null)
        'employeeId': saved['employee_id'].toString(),
      if (saved['from'] != null) 'from': saved['from'].toString(),
      if (saved['to'] != null) 'to': saved['to'].toString(),
      if (saved['status'] != null) 'status': saved['status'].toString(),
    };
    return params.entries
        .map((entry) => '${entry.key}=${Uri.encodeQueryComponent(entry.value)}')
        .join('&');
  }

  bool _applyFieldFilters() {
    final from = _from.text.trim();
    final to = _to.text.trim();
    if (!_validDate(from) || !_validDate(to)) {
      setState(() => _filterError = context.l10n.invalidDate);
      return false;
    }
    if (from.isNotEmpty && to.isNotEmpty && from.compareTo(to) > 0) {
      setState(() => _filterError = context.l10n.invalidDate);
      return false;
    }
    _filterError = null;
    _filters = ReportFilters(
      kind: _filters.kind,
      branchId: _branchId,
      departmentId: _departmentId,
      employeeId: _employeeId,
      from: from.isEmpty ? null : from,
      to: to.isEmpty ? null : to,
      status: _status,
    );
    return true;
  }

  void _restoreSavedFilters(ReportRun? last) {
    if (last == null) {
      return;
    }
    _from.text = last.filters['from']?.toString() ?? '';
    _to.text = last.filters['to']?.toString() ?? '';
    _status = last.filters['status']?.toString();
    _branchId = last.filters['branch_id']?.toString();
    _departmentId = last.filters['department_id']?.toString();
    _employeeId = last.filters['employee_id']?.toString();
  }

  Future<void> _loadLast() async {
    final cubit = _cubit;
    if (cubit == null) {
      return;
    }
    final op = ++_opSeq;
    final requested = _filters;
    final last = await cubit.loadLast(requested);
    if (!mounted || op != _opSeq || cubit != _cubit) {
      return;
    }
    if (cubit.state.error != null) {
      setState(() {
        _error = cubit.state.error;
        _loading = false;
      });
      return;
    }
    _restoreSavedFilters(last);
    setState(() {
      _last = last;
      _lastKind = requested.kind;
      _error = null;
      _loading = false;
    });
  }

  Future<void> _refresh() async {
    if (_refreshing) return;
    if (!_applyFieldFilters()) {
      return;
    }
    final cubit = _cubit;
    if (cubit == null) {
      return;
    }
    final op = ++_opSeq;
    final requested = _filters;
    setState(() {
      _refreshing = true;
      _refreshError = null;
    });
    final run = await cubit.refresh(requested);
    if (!mounted || op != _opSeq || cubit != _cubit) {
      return;
    }
    if (run == null) {
      setState(() {
        _refreshing = false;
        if (cubit.state.refreshError != null) {
          _refreshError = context.l10n.refreshFailedKeepLast;
        }
      });
      return;
    }
    setState(() {
      _last = run;
      _lastKind = requested.kind;
      _refreshing = false;
    });
    context.go(
      '/manager/${widget.companyId}/reports/result?${_resultQuery(run, requested.kind)}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AuroraScaffold(
      header: AuroraHeader(title: l10n.reportsTitle),
      bottomNavigationBar: ManagerNavBar(companyId: widget.companyId, index: 2),
      body: _loading
          ? SystemStateView(
              kind: SystemStateKind.loading,
              title: l10n.loading,
              body: l10n.reportsTitle,
            )
          : _error != null
          ? SystemStateView(
              kind: SystemStateKind.error,
              title: l10n.errorTitle,
              body: l10n.errorTitle,
            )
          : ListView(
              children: [
                Wrap(
                  spacing: 8,
                  children: [
                    for (final kind in const ['daily', 'movements', 'summary'])
                      ChoiceChip(
                        label: Text(
                          kind == 'daily'
                              ? l10n.daily
                              : kind == 'movements'
                              ? l10n.movements
                              : l10n.summary,
                        ),
                        selected: _filters.kind == kind,
                        onSelected: (_) {
                          if (!_applyFieldFilters()) {
                            return;
                          }
                          setState(() {
                            _filters = ReportFilters(
                              kind: kind,
                              branchId: _filters.branchId,
                              departmentId: _filters.departmentId,
                              employeeId: _filters.employeeId,
                              from: _filters.from,
                              to: _filters.to,
                              status: _filters.status,
                            );
                            _last = null;
                            _error = null;
                            _refreshError = null;
                            _refreshing = false;
                            _loading = true;
                          });
                          _loadLast();
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String?>(
                  // ignore: deprecated_member_use
                  value: _branchId,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: l10n.branch),
                  items: [
                    DropdownMenuItem<String?>(
                      value: null,
                      child: Text(l10n.allBranches),
                    ),
                    for (final branch in _branches)
                      DropdownMenuItem<String?>(
                        value: branch.id,
                        child: Text(branch.name),
                      ),
                  ],
                  onChanged: (value) => setState(() => _branchId = value),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String?>(
                  // ignore: deprecated_member_use
                  value: _departmentId,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: l10n.department),
                  items: [
                    DropdownMenuItem<String?>(
                      value: null,
                      child: Text(l10n.department),
                    ),
                    for (final department in _departments)
                      if (_branchId == null || department.branchId == _branchId)
                        DropdownMenuItem<String?>(
                          value: department.id,
                          child: Text(department.name),
                        ),
                  ],
                  onChanged: (value) => setState(() => _departmentId = value),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String?>(
                  // ignore: deprecated_member_use
                  value: _employeeId,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: l10n.employeeFilter),
                  items: [
                    DropdownMenuItem<String?>(
                      value: null,
                      child: Text(l10n.chooseEmployee),
                    ),
                    for (final employee in _employees)
                      if (_branchId == null ||
                          _branches.any(
                            (branch) =>
                                branch.id == _branchId &&
                                branch.name == employee.branchName,
                          ))
                        DropdownMenuItem<String?>(
                          value: employee.id,
                          child: Text('${employee.name} • ${employee.code}'),
                        ),
                  ],
                  onChanged: (value) => setState(() => _employeeId = value),
                ),
                const SizedBox(height: 8),
                AuroraField(label: l10n.fromDate, controller: _from, ltr: true),
                const SizedBox(height: 8),
                AuroraField(label: l10n.toDate, controller: _to, ltr: true),
                const SizedBox(height: 8),
                DropdownButtonFormField<String?>(
                  // ignore: deprecated_member_use
                  value: _status,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: l10n.statusFilter),
                  items: [
                    DropdownMenuItem<String?>(
                      value: null,
                      child: Text(l10n.statusFilter),
                    ),
                    for (final status in const [
                      'present',
                      'absent',
                      'partial',
                      'leave',
                      'mission',
                      'rest',
                      'holiday',
                    ])
                      DropdownMenuItem<String?>(
                        value: status,
                        child: Text(switch (status) {
                          'present' => l10n.present,
                          'absent' => l10n.absent,
                          'partial' => l10n.partialState,
                          'leave' => l10n.personalLeave,
                          'mission' => l10n.mission,
                          'rest' => l10n.rest,
                          'holiday' => l10n.publicHoliday,
                          _ => status,
                        }),
                      ),
                  ],
                  onChanged: (value) => setState(() => _status = value),
                ),
                if (_filterError != null) Text(_filterError!),
                const SizedBox(height: 12),
                if (_last == null)
                  SystemStateView(
                    kind: SystemStateKind.empty,
                    title: l10n.noSavedResult,
                    body: l10n.emptyReportBody,
                  )
                else ...[
                  if (_last!.stale) Text(l10n.staleReport),
                  Text(
                    l10n.lastComputed(
                      '${CairoTime.formatDate(_last!.calculatedAt)} ${CairoTime.formatHm(_last!.calculatedAt)}',
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      final run = _last!;
                      context.go(
                        '/manager/${widget.companyId}/reports/result?${_resultQuery(run, _lastKind)}',
                      );
                    },
                    child: Text(l10n.reportResults),
                  ),
                ],
                if (_refreshError != null) Text(_refreshError!),
                TextButton(
                  onPressed: () =>
                      context.go('/manager/${widget.companyId}/periods'),
                  child: Text(l10n.closeMonth),
                ),
              ],
            ),
      footer: PrimaryButton(
        label: l10n.refreshReport,
        busy: _refreshing,
        onPressed: _refreshing ? null : _refresh,
      ),
    );
  }
}
