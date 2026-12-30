import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design/aurora_tokens.dart';
import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/failure_l10n.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/network/app_failure.dart';
import '../../../employees/domain/employee_models.dart';
import '../../../employees/domain/employee_repository.dart';
import '../../domain/schedule_models.dart';
import '../../domain/schedule_repository.dart';
import '../bloc/schedule_cubit.dart';

class LeaveMissionsPage extends StatefulWidget {
  const LeaveMissionsPage({super.key, required this.companyId});
  final String companyId;

  @override
  State<LeaveMissionsPage> createState() => _LeaveMissionsPageState();
}

class _LeaveMissionsPageState extends State<LeaveMissionsPage> {
  String _kind = 'leave';
  bool _conflict = false;
  bool _resolved = false;
  List<EmployeeSummary> _employees = const [];
  final Set<String> _selected = {};
  DateTime _from = DateTime.now();
  DateTime _to = DateTime.now();
  String? _error;
  ScheduleCubit? _cubit;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _cubit ??= ScheduleCubit(
      repository: context.read<ScheduleRepository>(),
      companyId: widget.companyId,
      employeeRepository: context.read<EmployeeRepository>(),
    );
    if (_employees.isEmpty) {
      _loadEmployees();
    }
  }

  @override
  void dispose() {
    _cubit?.close();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
  }

  Future<void> _loadEmployees() async {
    final cubit = _cubit;
    if (cubit == null) {
      return;
    }
    await cubit.loadScopes();
    if (!mounted || cubit != _cubit) {
      return;
    }
    setState(() {
      _employees = cubit.state.employees;
      if (_employees.isNotEmpty && _selected.isEmpty) {
        _selected.add(_employees.first.id);
      }
      if (cubit.state.error != null) {
        _error = localizeFailure(context, cubit.state.error);
      }
    });
  }

  void _clearConsent() {
    _resolved = false;
    _conflict = false;
  }

  Future<void> _pick({required bool from}) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: from ? _from : _to,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked == null) {
      return;
    }
    setState(() {
      _clearConsent();
      if (from) {
        _from = picked;
        if (_to.isBefore(_from)) {
          _to = _from;
        }
      } else {
        _to = picked.isBefore(_from) ? _from : picked;
      }
    });
  }

  Future<void> _save() async {
    if (_selected.isEmpty) {
      setState(() => _error = context.l10n.requiredField);
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(context.l10n.leaveMissions),
        content: Text(
          '${context.l10n.confirmBulkSave}\n${_iso(_from)} → ${_iso(_to)} • ${_selected.length}',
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
    try {
      await _cubit!.saveExceptionsBulk(
        employeeIds: _selected.toList(),
        exception: ScheduleException(
          employeeName: '',
          kind: _kind,
          from: _from,
          to: _to,
        ),
        resolveConflict: _resolved,
      );
      if (mounted) {
        setState(() {
          _conflict = false;
          _resolved = false;
          _error = null;
        });
      }
    } on AppFailure catch (failure) {
      setState(() {
        if (failure.code == 'mission_conflict') {
          _conflict = !_resolved;
        } else {
          _error = localizeFailure(context, failure);
        }
      });
    }
  }

  String _iso(DateTime value) =>
      '${value.year}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final kinds = {
      'leave': l10n.personalLeave,
      'rest': l10n.rest,
      'holiday': l10n.publicHoliday,
      'exempt': l10n.exemption,
      'mission': l10n.mission,
    };
    return AuroraScaffold(
      header: AuroraHeader(
        title: l10n.leaveMissions,
        onBack: () => context.go('/manager/${widget.companyId}/more'),
      ),
      body: ListView(
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.fromDate),
            subtitle: LtrText(_iso(_from)),
            onTap: () => _pick(from: true),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.toDate),
            subtitle: LtrText(_iso(_to)),
            onTap: () => _pick(from: false),
          ),
          Text(l10n.bulkEmployees),
          for (final employee in _employees)
            CheckboxListTile(
              value: _selected.contains(employee.id),
              title: Text('${employee.name} • ${employee.code}'),
              onChanged: (selected) => setState(() {
                _clearConsent();
                if (selected == true) {
                  _selected.add(employee.id);
                } else {
                  _selected.remove(employee.id);
                }
              }),
            ),
          const SizedBox(height: 12),
          Text(l10n.requestType),
          Wrap(
            spacing: 8,
            children: [
              for (final entry in kinds.entries)
                ChoiceChip(
                  label: Text(entry.value),
                  selected: _kind == entry.key,
                  onSelected: (_) => setState(() {
                    _kind = entry.key;
                    _clearConsent();
                  }),
                ),
            ],
          ),
          if (_conflict) ...[
            const SizedBox(height: 12),
            Text(
              l10n.conflictBanner,
              style: const TextStyle(color: AuroraTokens.warning),
            ),
            TextButton(
              onPressed: () => setState(() {
                _resolved = true;
                _conflict = false;
              }),
              child: Text(l10n.resolveConflict),
            ),
          ],
          if (_error != null) Text(_error!),
        ],
      ),
      footer: PrimaryButton(
        label: _conflict ? l10n.saveRequestBlocked : l10n.saveRequest,
        onPressed: _conflict ? null : _save,
      ),
    );
  }
}
