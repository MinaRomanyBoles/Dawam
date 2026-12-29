import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/failure_l10n.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/network/app_failure.dart';
import '../../../organizations/domain/org_models.dart';
import '../../../organizations/domain/organization_repository.dart';
import '../../domain/employee_models.dart';
import '../../domain/employee_repository.dart';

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
  late Future<EmployeeSummary> _future;
  List<BranchSummary> _branches = const [];
  String? _branchId;
  DateTime _effectiveOn = DateTime.now();
  String? _pinOnce;
  String? _error;
  bool _blocked = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _future = context.read<EmployeeRepository>().getById(
      widget.companyId,
      widget.employeeId,
    );
    context
        .read<OrganizationRepository>()
        .listBranches(widget.companyId)
        .then((branches) {
          if (!mounted) {
            return;
          }
          setState(() {
            _branches = branches;
            if (branches.isNotEmpty) {
              _branchId = branches.first.id;
            }
          });
        })
        .catchError((Object error) {
          if (mounted) {
            setState(() => _error = localizeFailure(context, error));
          }
        });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pinOnce = null;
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
      body: FutureBuilder<EmployeeSummary>(
        future: _future,
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return SystemStateView(
              kind: snapshot.hasError
                  ? SystemStateKind.error
                  : SystemStateKind.loading,
              title: snapshot.hasError ? l10n.errorTitle : l10n.loading,
              body: localizeFailure(context, snapshot.error),
            );
          }
          final employee = snapshot.data!;
          return ListView(
            children: [
              Text(employee.name),
              LtrText(employee.code),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                // ignore: deprecated_member_use
                value: _branchId,
                decoration: InputDecoration(labelText: l10n.transferTarget),
                items: [
                  for (final branch in _branches)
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
                onPressed: _blocked || _branchId == null
                    ? null
                    : () async {
                        try {
                          await context.read<EmployeeRepository>().transfer(
                            companyId: widget.companyId,
                            employeeId: widget.employeeId,
                            branchId: _branchId!,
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
                  final pin = await context.read<EmployeeRepository>().resetPin(
                    widget.companyId,
                    widget.employeeId,
                  );
                  setState(() => _pinOnce = pin);
                },
              ),
              if (_pinOnce != null) ...[
                Text(l10n.pinShownOnce),
                LtrText(_pinOnce!),
              ],
              SecondaryButton(
                label: l10n.terminateEmployment,
                onPressed: () => context.read<EmployeeRepository>().terminate(
                  widget.companyId,
                  widget.employeeId,
                ),
              ),
              SecondaryButton(
                label: l10n.rehire,
                onPressed: _branchId == null
                    ? null
                    : () => context.read<EmployeeRepository>().rehire(
                        widget.companyId,
                        widget.employeeId,
                        _branchId!,
                      ),
              ),
              if (_error != null) Text(_error!),
            ],
          );
        },
      ),
    );
  }
}
