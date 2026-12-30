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

class AddEmployeePage extends StatefulWidget {
  const AddEmployeePage({super.key, required this.companyId});
  final String companyId;

  @override
  State<AddEmployeePage> createState() => _AddEmployeePageState();
}

class _AddEmployeePageState extends State<AddEmployeePage>
    with WidgetsBindingObserver {
  final _name = TextEditingController();
  EmployeesCubit? _cubit;
  String? _branchId;
  String? _departmentId;
  DateTime _hireDate = DateTime.now();
  bool _busy = false;
  String? _error;
  String? _pinOnce;
  String? _createdId;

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
    )..loadFormCatalog();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pinOnce = null;
    _name.dispose();
    _cubit?.close();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && _pinOnce != null) {
      setState(() => _pinOnce = null);
    }
  }

  Future<void> _pickHireDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _hireDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      setState(() => _hireDate = picked);
    }
  }

  Future<void> _save() async {
    final branchId =
        _branchId ??
        (_cubit!.state.branches.isEmpty
            ? null
            : _cubit!.state.branches.first.id);
    if (branchId == null || _name.text.trim().isEmpty) {
      setState(() => _error = context.l10n.requiredField);
      return;
    }
    setState(() => _busy = true);
    try {
      final created = await _cubit!.create(
        name: _name.text.trim(),
        branchId: branchId,
        departmentId: _departmentId,
        hireDate: _hireDate,
      );
      setState(() {
        _pinOnce = created.pinOnce;
        _createdId = created.employee.id;
      });
    } on AppFailure catch (failure) {
      setState(() => _error = localizeFailure(context, failure));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return BlocBuilder<EmployeesCubit, EmployeesState>(
      bloc: _cubit,
      builder: (context, state) {
        final branches = state.branches;
        final selectedBranchId =
            _branchId ?? (branches.isEmpty ? null : branches.first.id);
        final branchDepartments = state.departments
            .where((item) => item.branchId == selectedBranchId)
            .toList();
        return AuroraScaffold(
          header: AuroraHeader(
            title: l10n.addEmployee,
            onBack: () => context.go('/manager/${widget.companyId}/employees'),
          ),
          body: ListView(
            children: [
              Text(l10n.globalEmployeeId),
              Text(l10n.pinAfterSave),
              const SizedBox(height: 16),
              AuroraField(label: l10n.fullName, controller: _name),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                // ignore: deprecated_member_use
                value: selectedBranchId,
                isExpanded: true,
                decoration: InputDecoration(labelText: l10n.branch),
                items: [
                  for (final branch in branches)
                    DropdownMenuItem(
                      value: branch.id,
                      child: Text(branch.name),
                    ),
                ],
                onChanged: _createdId == null
                    ? (value) => setState(() {
                        _branchId = value;
                        _departmentId = null;
                      })
                    : null,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String?>(
                // ignore: deprecated_member_use
                value: _departmentId,
                isExpanded: true,
                decoration: InputDecoration(labelText: l10n.department),
                items: [
                  DropdownMenuItem<String?>(
                    value: null,
                    child: Text(l10n.noDepartment),
                  ),
                  for (final department in branchDepartments)
                    DropdownMenuItem<String?>(
                      value: department.id,
                      child: Text(department.name),
                    ),
                ],
                onChanged: _createdId == null
                    ? (value) => setState(() => _departmentId = value)
                    : null,
              ),
              const SizedBox(height: 12),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.hireDate),
                subtitle: LtrText(
                  '${_hireDate.year}-${_hireDate.month.toString().padLeft(2, '0')}-${_hireDate.day.toString().padLeft(2, '0')}',
                ),
                trailing: const Icon(Icons.event),
                onTap: _createdId == null ? _pickHireDate : null,
              ),
              if (_pinOnce != null) ...[
                const SizedBox(height: 16),
                Text(l10n.pinShownOnce),
                LtrText(
                  _pinOnce!,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ],
              if (_error != null) Text(_error!),
              if (state.error != null)
                Text(localizeFailure(context, state.error)),
            ],
          ),
          footer: PrimaryButton(
            label: l10n.saveOpenProfile,
            busy: _busy,
            onPressed: _createdId == null
                ? _save
                : () => context.go(
                    '/manager/${widget.companyId}/employees/$_createdId',
                  ),
          ),
        );
      },
    );
  }
}
