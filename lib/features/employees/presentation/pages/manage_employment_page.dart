import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/failure_l10n.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/network/app_failure.dart';
import '../../../organizations/domain/organization_repository.dart';
import '../../domain/employee_repository.dart';
import '../bloc/employees_cubit.dart';

class ManageEmploymentPage extends StatefulWidget {
  const ManageEmploymentPage({
    super.key,
    required this.companyId,
    required this.employeeId,
  });

  final String companyId;
  final String employeeId;

  @override
  State<ManageEmploymentPage> createState() => _ManageEmploymentPageState();
}

class _ManageEmploymentPageState extends State<ManageEmploymentPage>
    with WidgetsBindingObserver {
  EmployeesCubit? _cubit;
  String? _branchId;
  DateTime _effectiveOn = DateTime.now();
  String? _pinOnce;
  String? _error;
  bool _blocked = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_cubit != null) {
      return;
    }
    _cubit = EmployeesCubit(
      repository: context.read<EmployeeRepository>(),
      organizationRepository: context.read<OrganizationRepository>(),
      companyId: widget.companyId,
    )..loadManage(widget.employeeId);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pinOnce = null;
    _cubit?.close();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && _pinOnce != null) {
      setState(() => _pinOnce = null);
    }
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _effectiveOn,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      setState(() => _effectiveOn = picked);
    }
  }

  String? get _selectedBranchId {
    final branches = _cubit?.state.branches ?? const [];
    return _branchId ?? (branches.isEmpty ? null : branches.first.id);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AuroraScaffold(
      header: AuroraHeader(
        title: l10n.manageEmployment,
        onBack: () => context.go(
          '/manager/${widget.companyId}/employees/${widget.employeeId}',
        ),
      ),
      body: BlocBuilder<EmployeesCubit, EmployeesState>(
        bloc: _cubit,
        builder: (context, state) {
          if (state.loading || state.employee == null) {
            return SystemStateView(
              kind: state.error != null
                  ? SystemStateKind.error
                  : SystemStateKind.loading,
              title: state.error != null ? l10n.errorTitle : l10n.loading,
              body: localizeFailure(context, state.error),
            );
          }
          final employee = state.employee!;
          final selectedBranchId = _selectedBranchId;
          return ListView(
            children: [
              Text(employee.name),
              LtrText(employee.code),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                // ignore: deprecated_member_use
                value: selectedBranchId,
                decoration: InputDecoration(labelText: l10n.transferTarget),
                items: [
                  for (final branch in state.branches)
                    DropdownMenuItem(
                      value: branch.id,
                      child: Text(branch.name),
                    ),
                ],
                onChanged: (value) => setState(() => _branchId = value),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.transferDate),
                subtitle: LtrText(
                  '${_effectiveOn.year}-${_effectiveOn.month.toString().padLeft(2, '0')}-${_effectiveOn.day.toString().padLeft(2, '0')}',
                ),
                trailing: const Icon(Icons.event),
                onTap: _pickDate,
              ),
              if (_blocked) Text(l10n.transferBlocked),
              PrimaryButton(
                label: _blocked
                    ? l10n.confirmTransferBlocked
                    : l10n.confirmTransfer,
                onPressed: _blocked || selectedBranchId == null
                    ? null
                    : () async {
                        try {
                          await _cubit!.transfer(
                            employeeId: widget.employeeId,
                            branchId: selectedBranchId,
                            effectiveOn: _effectiveOn,
                          );
                        } on AppFailure catch (failure) {
                          setState(() {
                            _blocked = failure.code == 'open_attendance';
                            _error = localizeFailure(context, failure);
                          });
                        }
                      },
              ),
              const SizedBox(height: 16),
              Text(l10n.employmentActions),
              SecondaryButton(
                label: l10n.resetPin,
                onPressed: () async {
                  final pin = await _cubit!.resetPin(widget.employeeId);
                  setState(() => _pinOnce = pin);
                },
              ),
              if (_pinOnce != null) ...[
                Text(l10n.pinShownOnce),
                LtrText(_pinOnce!),
              ],
              SecondaryButton(
                label: l10n.terminateEmployment,
                onPressed: () => _cubit!.terminate(widget.employeeId),
              ),
              SecondaryButton(
                label: l10n.rehire,
                onPressed: selectedBranchId == null
                    ? null
                    : () => _cubit!.rehire(widget.employeeId, selectedBranchId),
              ),
              if (_error != null) Text(_error!),
            ],
          );
        },
      ),
    );
  }
}
