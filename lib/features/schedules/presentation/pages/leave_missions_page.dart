import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design/aurora_tokens.dart';
import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../employees/domain/employee_models.dart';
import '../../../employees/domain/employee_repository.dart';
import '../../domain/schedule_models.dart';
import '../../domain/schedule_repository.dart';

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
  String? _employeeId;
  DateTime _from = DateTime.now();
  DateTime _to = DateTime.now();
  String? _error;

  @override
  void initState() {
    super.initState();
    context
        .read<EmployeeRepository>()
        .list(widget.companyId)
        .then((rows) {
          if (!mounted) {
            return;
          }
          setState(() {
            _employees = rows;
            if (rows.isNotEmpty) {
              _employeeId = rows.first.id;
            }
          });
        })
        .catchError((Object error) {
          if (mounted) {
            setState(() => _error = error.toString());
          }
        });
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
    EmployeeSummary? employee;
    for (final row in _employees) {
      if (row.id == _employeeId) {
        employee = row;
        break;
      }
    }
    if (employee == null) {
      setState(() => _error = context.l10n.requiredField);
      return;
    }
    final conflict = await context.read<ScheduleRepository>().saveException(
      companyId: widget.companyId,
      exception: ScheduleException(
        employeeId: employee.id,
        employeeName: employee.name,
        kind: _kind,
        from: _from,
        to: _to,
      ),
      resolveConflict: _resolved,
    );
    setState(() {
      _conflict = conflict != null && !_resolved;
    });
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
          DropdownButtonFormField<String>(
            // ignore: deprecated_member_use
            value: _employeeId,
            decoration: InputDecoration(labelText: l10n.chooseEmployee),
            items: [
              for (final employee in _employees)
                DropdownMenuItem(
                  value: employee.id,
                  child: Text('${employee.name} • ${employee.code}'),
                ),
            ],
            onChanged: (value) => setState(() => _employeeId = value),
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
                  onSelected: (_) => setState(() => _kind = entry.key),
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
