import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/failure_l10n.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/network/app_failure.dart';
import '../../../employees/domain/employee_models.dart';
import '../../../employees/domain/employee_repository.dart';
import '../../../organizations/domain/org_models.dart';
import '../../../organizations/domain/organization_repository.dart';
import '../../domain/schedule_models.dart';
import '../../domain/schedule_repository.dart';
import '../bloc/schedule_cubit.dart';

class SchedulesPage extends StatefulWidget {
  const SchedulesPage({super.key, required this.companyId});
  final String companyId;

  @override
  State<SchedulesPage> createState() => _SchedulesPageState();
}

class _SchedulesPageState extends State<SchedulesPage> {
  ScheduleCubit? _cubit;
  ScheduleSummary? _schedule;
  Object? _error;
  bool _loading = true;
  String _scope = 'company';
  String? _branchId;
  String? _employeeId;
  final Set<String> _bulkEmployeeIds = {};
  List<BranchSummary> _branches = const [];
  List<EmployeeSummary> _employees = const [];
  int _viewSeq = 0;
  String? _scopeError;

  @override
  void initState() {
    super.initState();
    _loadScopes();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _cubit ??= ScheduleCubit(
      repository: context.read<ScheduleRepository>(),
      companyId: widget.companyId,
      organizationRepository: context.read<OrganizationRepository>(),
      employeeRepository: context.read<EmployeeRepository>(),
    );
    if (_branches.isEmpty && _employees.isEmpty) {
      _loadScopes();
    }
    if (_schedule == null && _error == null && _loading) {
      _reload();
    }
  }

  @override
  void dispose() {
    _cubit?.close();
    super.dispose();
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
      _employees = cubit.state.employees;
    });
  }

  List<EmployeeSummary> get _visibleEmployees {
    if (_branchId == null) {
      return _employees;
    }
    return [
      for (final employee in _employees)
        if (employee.branchId == _branchId ||
            (employee.branchId == null &&
                _branches.any(
                  (branch) =>
                      branch.id == _branchId &&
                      branch.name == employee.branchName,
                )))
          employee,
    ];
  }

  String? _branchIdFor(EmployeeSummary employee) {
    if (employee.branchId != null && employee.branchId!.isNotEmpty) {
      return employee.branchId;
    }
    for (final branch in _branches) {
      if (branch.name == employee.branchName) {
        return branch.id;
      }
    }
    return null;
  }

  String? _validateScope() {
    if (_scope == 'branch' &&
        (_branchId == null || _branchId!.trim().isEmpty)) {
      return 'branch_required';
    }
    if (_scope == 'employee') {
      final selected = _bulkEmployeeIds
          .where((id) => id.trim().isNotEmpty)
          .toList();
      if (selected.isEmpty ||
          _employeeId == null ||
          _employeeId!.trim().isEmpty) {
        return 'employee_required';
      }
    }
    return null;
  }

  void _clearInconsistentSelections() {
    if (_scope == 'company') {
      _branchId = null;
      _employeeId = null;
      _bulkEmployeeIds.clear();
      return;
    }
    if (_scope == 'branch') {
      _employeeId = null;
      _bulkEmployeeIds.clear();
      if (_branchId != null &&
          !_branches.any((branch) => branch.id == _branchId)) {
        _branchId = _branches.isEmpty ? null : _branches.first.id;
      }
      return;
    }
    _bulkEmployeeIds.removeWhere(
      (id) => !_visibleEmployees.any((employee) => employee.id == id),
    );
    if (_employeeId != null && !_bulkEmployeeIds.contains(_employeeId)) {
      _employeeId = _bulkEmployeeIds.isEmpty ? null : _bulkEmployeeIds.first;
    }
    if (_employeeId != null) {
      EmployeeSummary? selected;
      for (final employee in _employees) {
        if (employee.id == _employeeId) {
          selected = employee;
          break;
        }
      }
      if (selected != null) {
        _branchId = _branchIdFor(selected) ?? _branchId;
      }
    }
  }

  Future<void> _reload() async {
    final cubit = _cubit;
    if (cubit == null) {
      return;
    }
    final seq = ++_viewSeq;
    final scope = _scope;
    _clearInconsistentSelections();
    final scopeError = _validateScope();
    setState(() {
      _loading = true;
      _error = null;
      _scopeError = scopeError;
    });
    if (scopeError != null) {
      if (!mounted || seq != _viewSeq) {
        return;
      }
      setState(() {
        _schedule = null;
        _loading = false;
      });
      return;
    }
    final branchId = scope == 'company' ? null : _branchId;
    final employeeId = scope == 'employee' ? _employeeId : null;
    final summary = await cubit.load(
      branchId: branchId,
      employeeId: employeeId,
    );
    if (!mounted || cubit != _cubit || seq != _viewSeq || scope != _scope) {
      return;
    }
    setState(() {
      _schedule = summary ?? cubit.state.summary;
      _error = cubit.state.error;
      _loading = cubit.state.loading;
    });
  }

  String _weekdayLabel(BuildContext context, int weekday) {
    final l10n = context.l10n;
    return switch (weekday) {
      1 => l10n.weekday1,
      2 => l10n.weekday2,
      3 => l10n.weekday3,
      4 => l10n.weekday4,
      5 => l10n.weekday5,
      6 => l10n.weekday6,
      7 => l10n.weekday7,
      _ => '$weekday',
    };
  }

  Future<void> _datedOverride() async {
    final start = TextEditingController(text: _schedule?.startHm ?? '09:00');
    final end = TextEditingController(text: _schedule?.endHm ?? '17:00');
    var day = DateTime.now();
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialog) {
            final l10n = context.l10n;
            return AlertDialog(
              title: Text(l10n.datedOverride),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l10n.effective),
                    subtitle: LtrText(
                      '${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}',
                    ),
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: day,
                        firstDate: DateTime(day.year - 1),
                        lastDate: DateTime(day.year + 1),
                      );
                      if (picked != null) {
                        setDialog(() => day = picked);
                      }
                    },
                  ),
                  AuroraField(
                    label: l10n.shiftStart,
                    controller: start,
                    ltr: true,
                  ),
                  const SizedBox(height: 12),
                  AuroraField(label: l10n.shiftEnd, controller: end, ltr: true),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: Text(l10n.cancel),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: Text(l10n.save),
                ),
              ],
            );
          },
        );
      },
    );
    if (saved != true || !mounted) {
      start.dispose();
      end.dispose();
      return;
    }
    final scopeError = _validateScope();
    if (scopeError != null) {
      start.dispose();
      end.dispose();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              localizeFailure(
                context,
                AppFailure(
                  FailureKind.validation,
                  scopeError,
                  code: scopeError,
                ),
              ),
            ),
          ),
        );
      }
      return;
    }
    final intendedScope = _scope;
    final intendedBranch = _scope == 'branch' ? _branchId : null;
    final intendedEmployees = _scope == 'employee'
        ? _bulkEmployeeIds.toList()
        : const <String>[];
    try {
      if (intendedScope == 'employee' && intendedEmployees.length > 1) {
        await _cubit!.saveExceptionsBulk(
          employeeIds: intendedEmployees,
          exception: ScheduleException(
            employeeName: '',
            kind: 'shift',
            from: day,
            to: day,
            shiftOverride: {'start': start.text.trim(), 'end': end.text.trim()},
          ),
          resolveConflict: false,
        );
      } else {
        await _cubit!.saveException(
          exception: ScheduleException(
            employeeName: '',
            kind: 'shift',
            from: day,
            to: day,
            employeeId: intendedScope == 'employee' ? _employeeId : null,
            branchId: intendedBranch,
            shiftOverride: {'start': start.text.trim(), 'end': end.text.trim()},
          ),
          resolveConflict: false,
        );
      }
      if (mounted) {
        await _reload();
      }
    } on AppFailure catch (failure) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(localizeFailure(context, failure))),
        );
      }
    } finally {
      start.dispose();
      end.dispose();
    }
  }

  String _sourceLabel(BuildContext context, ScheduleSummary schedule) {
    final l10n = context.l10n;
    if (!schedule.inherited) {
      return l10n.scheduleScope;
    }
    return schedule.sourceScope == 'branch'
        ? l10n.inheritedFromBranch
        : l10n.inheritedFromCompany;
  }

  Future<void> _edit(ScheduleSummary schedule) async {
    final start = TextEditingController(text: schedule.startHm);
    final end = TextEditingController(text: schedule.endHm);
    var effective = DateTime.tryParse(schedule.effectiveOn) ?? DateTime.now();
    var restDays = <int>{
      for (var weekday = 1; weekday <= 7; weekday++)
        if (!schedule.weekPattern.containsKey('$weekday')) weekday,
    };
    final dayStarts = {
      for (var weekday = 1; weekday <= 7; weekday++)
        weekday: TextEditingController(
          text: schedule.weekPattern['$weekday']?['start'] ?? schedule.startHm,
        ),
    };
    final dayEnds = {
      for (var weekday = 1; weekday <= 7; weekday++)
        weekday: TextEditingController(
          text: schedule.weekPattern['$weekday']?['end'] ?? schedule.endHm,
        ),
    };
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialog) {
            final l10n = context.l10n;
            return AlertDialog(
              title: Text(l10n.addOrEditShift),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AuroraField(
                      label: l10n.shiftStart,
                      controller: start,
                      ltr: true,
                    ),
                    const SizedBox(height: 12),
                    AuroraField(
                      label: l10n.shiftEnd,
                      controller: end,
                      ltr: true,
                    ),
                    Text(l10n.weeklyRest),
                    Wrap(
                      spacing: 4,
                      children: [
                        for (var weekday = 1; weekday <= 7; weekday++)
                          FilterChip(
                            label: Text(_weekdayLabel(context, weekday)),
                            selected: restDays.contains(weekday),
                            onSelected: (selected) => setDialog(() {
                              if (selected) {
                                restDays.add(weekday);
                              } else {
                                restDays.remove(weekday);
                              }
                            }),
                          ),
                      ],
                    ),
                    Text(l10n.perDayHours),
                    for (var weekday = 1; weekday <= 7; weekday++)
                      if (!restDays.contains(weekday))
                        Row(
                          children: [
                            Text(_weekdayLabel(context, weekday)),
                            const SizedBox(width: 8),
                            Expanded(
                              child: AuroraField(
                                label: l10n.shiftStart,
                                controller: dayStarts[weekday]!,
                                ltr: true,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: AuroraField(
                                label: l10n.shiftEnd,
                                controller: dayEnds[weekday]!,
                                ltr: true,
                              ),
                            ),
                          ],
                        ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(l10n.effective),
                      subtitle: LtrText(
                        '${effective.year}-${effective.month.toString().padLeft(2, '0')}-${effective.day.toString().padLeft(2, '0')}',
                      ),
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: effective,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2100),
                        );
                        if (picked != null) {
                          setDialog(() => effective = picked);
                        }
                      },
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: Text(l10n.cancel),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: Text(l10n.save),
                ),
              ],
            );
          },
        );
      },
    );
    if (saved != true || !mounted) {
      start.dispose();
      end.dispose();
      for (final controller in [...dayStarts.values, ...dayEnds.values]) {
        controller.dispose();
      }
      return;
    }
    try {
      final pattern = {
        for (var weekday = 1; weekday <= 7; weekday++)
          '$weekday': restDays.contains(weekday)
              ? null
              : {
                  'start': dayStarts[weekday]!.text.trim().isEmpty
                      ? start.text.trim()
                      : dayStarts[weekday]!.text.trim(),
                  'end': dayEnds[weekday]!.text.trim().isEmpty
                      ? end.text.trim()
                      : dayEnds[weekday]!.text.trim(),
                },
      };
      final cubit = _cubit;
      if (cubit == null) {
        return;
      }
      final scopeError = _validateScope();
      if (scopeError != null) {
        throw AppFailure(FailureKind.validation, scopeError, code: scopeError);
      }
      final intendedScope = _scope;
      final intendedBranch = intendedScope == 'company' ? null : _branchId;
      final intendedEmployee = intendedScope == 'employee' ? _employeeId : null;
      final intendedEmployees = intendedScope == 'employee'
          ? _bulkEmployeeIds.toList()
          : const <String>[];
      if (intendedScope == 'employee' && intendedEmployees.length > 1) {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text(context.l10n.workSchedules),
            content: Text(
              '${context.l10n.confirmBulkSave}\n${_bulkEmployeeIds.length}',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: Text(context.l10n.cancel),
              ),
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: Text(context.l10n.save),
              ),
            ],
          ),
        );
        if (confirmed != true || !mounted) {
          return;
        }
        await cubit.saveSchedulesBulk(
          employeeIds: intendedEmployees,
          startHm: start.text.trim(),
          endHm: end.text.trim(),
          effectiveOn: effective,
          weekPattern: pattern,
        );
      } else {
        await cubit.saveSchedule(
          startHm: start.text.trim(),
          endHm: end.text.trim(),
          effectiveOn: effective,
          branchId: intendedEmployee == null ? intendedBranch : null,
          employeeId: intendedEmployee,
          weekPattern: pattern,
        );
      }
      await _reload();
    } on AppFailure catch (failure) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(localizeFailure(context, failure))),
        );
      }
    } finally {
      start.dispose();
      end.dispose();
      for (final controller in [...dayStarts.values, ...dayEnds.values]) {
        controller.dispose();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AuroraScaffold(
      header: AuroraHeader(
        title: l10n.workSchedules,
        onBack: () => context.go('/manager/${widget.companyId}/more'),
      ),
      body: Builder(
        builder: (context) {
          if (_loading &&
              _schedule == null &&
              _scopeError == null &&
              _branches.isEmpty &&
              _employees.isEmpty) {
            return SystemStateView(
              kind: SystemStateKind.loading,
              title: l10n.loading,
              body: l10n.workSchedules,
            );
          }
          if (_error != null && _schedule == null && _scopeError == null) {
            return SystemStateView(
              kind: SystemStateKind.error,
              title: l10n.errorTitle,
              body: localizeFailure(context, _error),
            );
          }
          final schedule = _schedule;
          if (schedule == null && _scopeError == null && _loading) {
            return SystemStateView(
              kind: SystemStateKind.loading,
              title: l10n.loading,
              body: l10n.workSchedules,
            );
          }
          return ListView(
            children: [
              Text(l10n.scheduleScope),
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: Text(l10n.companyScope),
                    selected: _scope == 'company',
                    onSelected: (_) => setState(() {
                      _scope = 'company';
                      _clearInconsistentSelections();
                      _reload();
                    }),
                  ),
                  ChoiceChip(
                    label: Text(l10n.branch),
                    selected: _scope == 'branch',
                    onSelected: (_) => setState(() {
                      _scope = 'branch';
                      _employeeId = null;
                      _bulkEmployeeIds.clear();
                      _branchId ??= _branches.isEmpty
                          ? null
                          : _branches.first.id;
                      _reload();
                    }),
                  ),
                  ChoiceChip(
                    label: Text(l10n.employeeScope),
                    selected: _scope == 'employee',
                    onSelected: (_) => setState(() {
                      _scope = 'employee';
                      if (_employeeId == null ||
                          !_employees.any(
                            (employee) => employee.id == _employeeId,
                          )) {
                        _employeeId = _visibleEmployees.isEmpty
                            ? null
                            : _visibleEmployees.first.id;
                      }
                      if (_employeeId != null) {
                        _bulkEmployeeIds
                          ..clear()
                          ..add(_employeeId!);
                        for (final employee in _employees) {
                          if (employee.id == _employeeId) {
                            _branchId = _branchIdFor(employee) ?? _branchId;
                            break;
                          }
                        }
                      } else {
                        _bulkEmployeeIds.clear();
                      }
                      _reload();
                    }),
                  ),
                ],
              ),
              if (_scope != 'company')
                DropdownButtonFormField<String>(
                  // ignore: deprecated_member_use
                  value: _branchId,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: l10n.branch),
                  items: [
                    for (final branch in _branches)
                      DropdownMenuItem(
                        value: branch.id,
                        child: Text(branch.name),
                      ),
                  ],
                  onChanged: (value) => setState(() {
                    _branchId = value;
                    if (_scope == 'employee') {
                      _bulkEmployeeIds.clear();
                      _employeeId = null;
                    }
                    _reload();
                  }),
                ),
              if (_scope == 'employee') ...[
                Text(l10n.bulkEmployees),
                for (final employee in _visibleEmployees)
                  CheckboxListTile(
                    value: _bulkEmployeeIds.contains(employee.id),
                    title: Text('${employee.name} • ${employee.code}'),
                    onChanged: (selected) => setState(() {
                      if (selected == true) {
                        _bulkEmployeeIds.add(employee.id);
                        _branchId = _branchIdFor(employee) ?? _branchId;
                      } else {
                        _bulkEmployeeIds.remove(employee.id);
                      }
                      _employeeId = _bulkEmployeeIds.isEmpty
                          ? null
                          : _bulkEmployeeIds.first;
                      _reload();
                    }),
                  ),
              ],
              if (_scopeError != null)
                Text(
                  _scopeError == 'branch_required'
                      ? l10n.scheduleBranchRequired
                      : l10n.scheduleEmployeeRequired,
                ),
              if (schedule != null)
                GlassCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l10n.weeklySchedule(schedule.branchName)),
                      Text(_sourceLabel(context, schedule)),
                      Text('${l10n.effective}: '),
                      LtrText(schedule.effectiveOn),
                      if (schedule.inherited) Text(l10n.inherited),
                      LtrText('${schedule.startHm} – ${schedule.endHm}'),
                      Text(
                        '${l10n.weeklyRest}: ${_weekdayLabel(context, schedule.restWeekday)}',
                      ),
                      Text(l10n.weekdays),
                      for (final day in schedule.days)
                        LtrText(
                          '${_weekdayLabel(context, day.weekday)}: ${day.startHm} – ${day.endHm}',
                        ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
      footer: Column(
        children: [
          PrimaryButton(
            label: l10n.addOrEditShift,
            onPressed: () async {
              final schedule = _schedule;
              if (_validateScope() != null) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      _scope == 'branch'
                          ? l10n.scheduleBranchRequired
                          : l10n.scheduleEmployeeRequired,
                    ),
                  ),
                );
                return;
              }
              if (schedule != null && mounted) {
                await _edit(schedule);
              }
            },
          ),
          TextButton(
            onPressed: () async {
              if (_validateScope() != null) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      _scope == 'branch'
                          ? l10n.scheduleBranchRequired
                          : l10n.scheduleEmployeeRequired,
                    ),
                  ),
                );
                return;
              }
              await _datedOverride();
            },
            child: Text(l10n.datedOverride),
          ),
          TextButton(
            onPressed: () =>
                context.go('/manager/${widget.companyId}/exceptions'),
            child: Text(l10n.leaveMissions),
          ),
        ],
      ),
    );
  }
}
