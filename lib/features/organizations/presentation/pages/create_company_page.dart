import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/company_flow_coordinator.dart';
import '../../../../core/design/aurora_tokens.dart';
import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/failure_l10n.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/network/app_failure.dart';
import '../../domain/organization_repository.dart';
import '../../domain/radius_validator.dart';
import '../bloc/organization_cubit.dart';

class CreateCompanyPage extends StatefulWidget {
  const CreateCompanyPage({super.key});

  @override
  State<CreateCompanyPage> createState() => _CreateCompanyPageState();
}

class _CreateCompanyPageState extends State<CreateCompanyPage> {
  final _name = TextEditingController();
  final _branch = TextEditingController();
  final _branchRadius = TextEditingController(
    text: '$kDefaultVerificationRadiusM',
  );
  final _department = TextEditingController();
  OrganizationCubit? _cubit;
  bool _busy = false;
  String? _error;
  String? _radiusError;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _cubit ??= OrganizationCubit(
      repository: context.read<OrganizationRepository>(),
    );
  }

  @override
  void dispose() {
    _name.dispose();
    _branch.dispose();
    _branchRadius.dispose();
    _department.dispose();
    _cubit?.close();
    super.dispose();
  }

  String _localizedRadiusError(RadiusValidationError error) {
    final l10n = context.l10n;
    switch (error) {
      case RadiusValidationError.blank:
        return l10n.radiusErrorBlank;
      case RadiusValidationError.invalidFormat:
        return l10n.radiusErrorInvalid;
      case RadiusValidationError.nonPositive:
        return l10n.radiusErrorPositive;
      case RadiusValidationError.overflow:
        return l10n.radiusErrorOverflow;
    }
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      setState(() => _error = context.l10n.requiredField);
      return;
    }
    final firstBranch = _branch.text.trim();
    int? parsedBranchRadius;
    if (firstBranch.isNotEmpty) {
      final parsed = parseVerificationRadius(_branchRadius.text);
      if (!parsed.isValid) {
        setState(() {
          _radiusError = _localizedRadiusError(parsed.error!);
          _error = null;
        });
        return;
      }
      parsedBranchRadius = parsed.value;
    }
    setState(() {
      _busy = true;
      _error = null;
      _radiusError = null;
    });
    try {
      final company = await _cubit!.createCompany(
        name: _name.text.trim(),
        firstBranch: firstBranch.isEmpty ? null : firstBranch,
        firstBranchRadiusM: parsedBranchRadius,
        department: _department.text.trim().isEmpty
            ? null
            : _department.text.trim(),
      );
      if (!mounted) return;
      context.read<CompanyFlowCoordinator>().selectCompany(company.id);
      context.go('/manager/${company.id}');
    } on AppFailure catch (failure) {
      setState(() {
        if (failure.code == 'backend_upgrade_required') {
          _error = context.l10n.backendUpgradeRequired;
        } else if (failure.kind == FailureKind.config) {
          _error = context.l10n.configMissing;
        } else {
          _error = localizeFailure(context, failure);
        }
      });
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
          const SizedBox(height: 12),
          AuroraField(
            label: l10n.verificationRadiusLabel,
            controller: _branchRadius,
            hint: l10n.verificationRadiusHint,
            keyboardType: TextInputType.number,
            ltr: true,
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              onPressed: _busy
                  ? null
                  : () {
                      setState(() {
                        _branchRadius.text = '$kDefaultVerificationRadiusM';
                        _radiusError = null;
                      });
                    },
              child: Text(l10n.resetToDefaultRadius),
            ),
          ),
          if (_radiusError != null)
            Text(
              _radiusError!,
              style: const TextStyle(color: AuroraTokens.error),
            ),
          const SizedBox(height: 16),
          AuroraField(
            label: '${l10n.defaultDepartment} (${l10n.optional})',
            controller: _department,
          ),
          if (_error != null)
            Text(_error!, style: const TextStyle(color: AuroraTokens.error)),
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
