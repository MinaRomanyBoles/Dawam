import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/company_flow_coordinator.dart';
import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/design/manager_nav.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/time/cairo_time.dart';
import '../../domain/report_models.dart';
import '../../domain/report_repository.dart';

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
  final _status = TextEditingController();
  final _branch = TextEditingController();
  final _department = TextEditingController();
  final _employee = TextEditingController();
  String? _filterError;

  @override
  void initState() {
    super.initState();
    _loadLast();
  }

  @override
  void dispose() {
    _from.dispose();
    _to.dispose();
    _status.dispose();
    _branch.dispose();
    _department.dispose();
    _employee.dispose();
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
    _filterError = null;
    _filters = ReportFilters(
      kind: _filters.kind,
      branchId: _branch.text.trim().isEmpty ? null : _branch.text.trim(),
      departmentId: _department.text.trim().isEmpty
          ? null
          : _department.text.trim(),
      employeeId: _employee.text.trim().isEmpty ? null : _employee.text.trim(),
      from: from.isEmpty ? null : from,
      to: to.isEmpty ? null : to,
      status: _status.text.trim().isEmpty ? null : _status.text.trim(),
    );
    return true;
  }

  void _restoreSavedFilters(ReportRun? last) {
    if (last == null) {
      return;
    }
    _from.text = last.filters['from']?.toString() ?? '';
    _to.text = last.filters['to']?.toString() ?? '';
    _status.text = last.filters['status']?.toString() ?? '';
    _branch.text = last.filters['branch_id']?.toString() ?? '';
    _department.text = last.filters['department_id']?.toString() ?? '';
    _employee.text = last.filters['employee_id']?.toString() ?? '';
  }

  Future<void> _loadLast() async {
    final coordinator = context.read<CompanyFlowCoordinator>();
    final started = coordinator.generation;
    final op = ++_opSeq;
    final requested = _filters;
    try {
      final last = await context.read<ReportRepository>().readLast(
        widget.companyId,
        requested,
      );
      if (!mounted ||
          op != _opSeq ||
          coordinator.acceptIfCurrent(
                companyId: widget.companyId,
                startedGeneration: started,
                value: true,
              ) ==
              null) {
        return;
      }
      _restoreSavedFilters(last);
      setState(() {
        _last = last;
        _lastKind = requested.kind;
        _error = null;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || op != _opSeq) return;
      if (coordinator.acceptIfCurrent(
            companyId: widget.companyId,
            startedGeneration: started,
            value: true,
          ) ==
          null) {
        return;
      }
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  Future<void> _refresh() async {
    if (_refreshing) return;
    if (!_applyFieldFilters()) {
      return;
    }
    final coordinator = context.read<CompanyFlowCoordinator>();
    final started = coordinator.generation;
    final op = ++_opSeq;
    final requested = _filters;
    setState(() {
      _refreshing = true;
      _refreshError = null;
    });
    try {
      final run = await context.read<ReportRepository>().refresh(
        widget.companyId,
        requested,
      );
      final accepted = coordinator.acceptIfCurrent(
        companyId: widget.companyId,
        startedGeneration: started,
        value: run,
      );
      if (!mounted || op != _opSeq || accepted == null) return;
      setState(() {
        _last = accepted;
        _lastKind = requested.kind;
      });
      context.go(
        '/manager/${widget.companyId}/reports/result?${_resultQuery(accepted, requested.kind)}',
      );
    } catch (_) {
      if (!mounted || op != _opSeq) return;
      if (coordinator.acceptIfCurrent(
            companyId: widget.companyId,
            startedGeneration: started,
            value: true,
          ) ==
          null) {
        return;
      }
      setState(() => _refreshError = context.l10n.refreshFailedKeepLast);
    } finally {
      if (mounted && op == _opSeq) {
        setState(() => _refreshing = false);
      }
    }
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
              body: _error.toString(),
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
                AuroraField(label: l10n.branch, controller: _branch, ltr: true),
                const SizedBox(height: 8),
                AuroraField(
                  label: l10n.department,
                  controller: _department,
                  ltr: true,
                ),
                const SizedBox(height: 8),
                AuroraField(
                  label: l10n.employeeFilter,
                  controller: _employee,
                  ltr: true,
                ),
                const SizedBox(height: 8),
                AuroraField(label: l10n.fromDate, controller: _from, ltr: true),
                const SizedBox(height: 8),
                AuroraField(label: l10n.toDate, controller: _to, ltr: true),
                const SizedBox(height: 8),
                AuroraField(
                  label: l10n.statusFilter,
                  controller: _status,
                  ltr: true,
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
                    l10n.lastComputed(CairoTime.formatHm(_last!.calculatedAt)),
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
