import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/network/app_failure.dart';
import '../../domain/org_models.dart';
import '../../domain/organization_repository.dart';

class CompaniesBranchesPage extends StatefulWidget {
  const CompaniesBranchesPage({super.key, required this.companyId});

  final String companyId;

  @override
  State<CompaniesBranchesPage> createState() => _CompaniesBranchesPageState();
}

class _CompaniesBranchesPageState extends State<CompaniesBranchesPage> {
  late Future<List<BranchSummary>> _future;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void didUpdateWidget(covariant CompaniesBranchesPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.companyId != widget.companyId) {
      setState(_reload);
    }
  }

  void _reload() {
    _future = context.read<OrganizationRepository>().listBranches(
      widget.companyId,
    );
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
      body: FutureBuilder<List<BranchSummary>>(
        future: _future,
        builder: (context, snapshot) {
          if (!snapshot.hasData && !snapshot.hasError) {
            return SystemStateView(
              kind: SystemStateKind.loading,
              title: l10n.loading,
              body: l10n.registeredBranches,
            );
          }
          if (snapshot.hasError) {
            final err = snapshot.error;
            final body =
                err is AppFailure && err.code == 'backend_upgrade_required'
                ? l10n.backendUpgradeRequired
                : err.toString();
            return SystemStateView(
              kind: SystemStateKind.error,
              title: l10n.errorTitle,
              body: body,
              actionLabel: l10n.retry,
              onAction: () => setState(_reload),
            );
          }
          final branches = snapshot.data ?? const [];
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
