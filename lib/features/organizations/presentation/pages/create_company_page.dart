import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/company_flow_coordinator.dart';
import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/network/app_failure.dart';
import '../../domain/organization_repository.dart';

class CreateCompanyPage extends StatefulWidget {
  const CreateCompanyPage({super.key});

  @override
  State<CreateCompanyPage> createState() => _CreateCompanyPageState();
}

class _CreateCompanyPageState extends State<CreateCompanyPage> {
  final _name = TextEditingController();
  final _branch = TextEditingController();
  final _department = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _branch.dispose();
    _department.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      setState(() => _error = context.l10n.requiredField);
      return;
    }
    setState(() => _busy = true);
    try {
      final company = await context
          .read<OrganizationRepository>()
          .createCompany(
            name: _name.text.trim(),
            firstBranch: _branch.text.trim().isEmpty
                ? null
                : _branch.text.trim(),
            department: _department.text.trim().isEmpty
                ? null
                : _department.text.trim(),
          );
      if (!mounted) return;
      context.read<CompanyFlowCoordinator>().selectCompany(company.id);
      context.go('/manager/${company.id}');
    } on AppFailure catch (failure) {
      setState(
        () => _error = failure.kind == FailureKind.config
            ? context.l10n.configMissing
            : failure.message,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AuroraScaffold(
      header: AuroraHeader(
        title: l10n.createCompanyTitle,
        onBack: () => context.go('/manager/companies'),
      ),
      body: ListView(
        children: [
          Text(
            l10n.workspaceDetails,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          Text(l10n.createCompanyBody),
          const SizedBox(height: 16),
          AuroraField(label: l10n.companyName, controller: _name),
          const SizedBox(height: 16),
          AuroraField(
            label: '${l10n.firstBranch} (${l10n.optional})',
            controller: _branch,
          ),
          const SizedBox(height: 16),
          AuroraField(
            label: '${l10n.defaultDepartment} (${l10n.optional})',
            controller: _department,
          ),
          if (_error != null) Text(_error!),
        ],
      ),
      footer: PrimaryButton(
        label: l10n.saveAndManage,
        busy: _busy,
        onPressed: _save,
      ),
    );
  }
}
