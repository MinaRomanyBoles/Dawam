import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/company_flow_coordinator.dart';
import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/network/app_failure.dart';
import '../../../auth/presentation/bloc/session_bloc.dart';
import '../../domain/org_models.dart';
import '../../domain/organization_repository.dart';

class CompanyPickerPage extends StatefulWidget {
  const CompanyPickerPage({super.key});

  @override
  State<CompanyPickerPage> createState() => _CompanyPickerPageState();
}

class _CompanyPickerPageState extends State<CompanyPickerPage> {
  late Future<List<CompanySummary>> _future;

  @override
  void initState() {
    super.initState();
    _future = context.read<OrganizationRepository>().listCompanies();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AuroraScaffold(
      header: Row(
        children: [
          Text(l10n.appName, style: Theme.of(context).textTheme.titleMedium),
          const Spacer(),
          TextButton(
            onPressed: () {
              context.read<SessionBloc>().add(const SessionSignedOut());
              context.go('/');
            },
            child: Text(l10n.signOut),
          ),
        ],
      ),
      body: FutureBuilder<List<CompanySummary>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return SystemStateView(
              kind: SystemStateKind.loading,
              title: l10n.loading,
              body: l10n.selectCompanySubtitle,
            );
          }
          if (snapshot.hasError) {
            final error = snapshot.error;
            return SystemStateView(
              kind: SystemStateKind.error,
              title: l10n.errorTitle,
              body: error is AppFailure && error.kind == FailureKind.config
                  ? l10n.configMissing
                  : l10n.errorTitle,
              actionLabel: l10n.retry,
              onAction: () => setState(() {
                _future = context
                    .read<OrganizationRepository>()
                    .listCompanies();
              }),
            );
          }
          final companies = snapshot.data ?? const [];
          if (companies.isEmpty) {
            return SystemStateView(
              kind: SystemStateKind.empty,
              title: l10n.empty,
              body: l10n.emptyCompanies,
              actionLabel: l10n.createCompany,
              onAction: () => context.go('/auth/company'),
            );
          }
          return ListView(
            children: [
              Text(
                l10n.selectCompany,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              Text(l10n.selectCompanySubtitle),
              const SizedBox(height: 16),
              for (final company in companies)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: GlassCard(
                    child: ListTile(
                      title: Text(company.name),
                      subtitle: Text(l10n.activeBranches(company.branchCount)),
                      onTap: () {
                        context.read<CompanyFlowCoordinator>().selectCompany(
                          company.id,
                        );
                        context.go('/manager/${company.id}');
                      },
                    ),
                  ),
                ),
            ],
          );
        },
      ),
      footer: PrimaryButton(
        label: l10n.createCompany,
        onPressed: () => context.go('/auth/company'),
      ),
    );
  }
}
