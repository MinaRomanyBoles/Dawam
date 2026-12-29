import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/network/app_failure.dart';
import '../../../../core/l10n/failure_l10n.dart';
import '../../domain/organization_repository.dart';
import '../bloc/organization_cubit.dart';

class CompaniesBranchesPage extends StatefulWidget {
  const CompaniesBranchesPage({super.key, required this.companyId});

  final String companyId;

  @override
  State<CompaniesBranchesPage> createState() => _CompaniesBranchesPageState();
}

class _CompaniesBranchesPageState extends State<CompaniesBranchesPage> {
  OrganizationCubit? _cubit;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _cubit ??= OrganizationCubit(
      repository: context.read<OrganizationRepository>(),
      companyId: widget.companyId,
    )..load();
  }

  @override
  void didUpdateWidget(covariant CompaniesBranchesPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.companyId != widget.companyId) {
      _cubit?.close();
      _cubit = OrganizationCubit(
        repository: context.read<OrganizationRepository>(),
        companyId: widget.companyId,
      )..load();
    }
  }

  @override
  void dispose() {
    _cubit?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AuroraScaffold(
      header: AuroraHeader(
        title: l10n.companiesBranches,
        onBack: () => context.go('/manager/${widget.companyId}/more'),
        trailing: IconButton(
          tooltip: l10n.createCompany,
          onPressed: () => context.go('/auth/company'),
          icon: const Icon(Icons.add),
        ),
      ),
      body: BlocBuilder<OrganizationCubit, OrganizationState>(
        bloc: _cubit,
        builder: (context, snapshot) {
          if (snapshot.loading && snapshot.branches.isEmpty) {
            return SystemStateView(
              kind: SystemStateKind.loading,
              title: l10n.loading,
              body: l10n.registeredBranches,
            );
          }
          if (snapshot.error != null) {
            final err = snapshot.error;
            final body =
                err is AppFailure && err.code == 'backend_upgrade_required'
                ? l10n.backendUpgradeRequired
                : localizeFailure(context, err);
            return SystemStateView(
              kind: SystemStateKind.error,
              title: l10n.errorTitle,
              body: body,
              actionLabel: l10n.retry,
              onAction: () => _cubit?.load(),
            );
          }
          final branches = snapshot.branches;
          if (branches.isEmpty) {
            return SystemStateView(
              kind: SystemStateKind.empty,
              title: l10n.empty,
              body: l10n.registeredBranches,
              actionLabel: l10n.addBranch,
              onAction: () =>
                  context.go('/manager/${widget.companyId}/branches/new'),
            );
          }
          return ListView(
            children: [
              TextButton(
                onPressed: () => context.go('/manager/companies'),
                child: Text(l10n.switchCompany),
              ),
              Text(l10n.registeredBranches),
              for (final branch in branches)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: GlassCard(
                    child: ListTile(
                      title: Text(branch.name),
                      subtitle: Text(
                        '${l10n.meters('${branch.verificationRadiusM}')} • ${branch.employeeCount}',
                      ),
                      trailing: TextButton(
                        onPressed: () => context.go(
                          '/manager/${widget.companyId}/branches/${branch.id}',
                        ),
                        child: Text(l10n.edit),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
      footer: PrimaryButton(
        label: l10n.addBranch,
        onPressed: () =>
            context.go('/manager/${widget.companyId}/branches/new'),
      ),
    );
  }
}
