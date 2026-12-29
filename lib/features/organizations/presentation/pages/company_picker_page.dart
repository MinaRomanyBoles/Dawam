import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/company_flow_coordinator.dart';
import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/network/app_failure.dart';
import '../../../auth/presentation/bloc/session_bloc.dart';
import '../../domain/organization_repository.dart';
import '../bloc/organization_cubit.dart';

class CompanyPickerPage extends StatefulWidget {
  const CompanyPickerPage({super.key});

  @override
  State<CompanyPickerPage> createState() => _CompanyPickerPageState();
}

class _CompanyPickerPageState extends State<CompanyPickerPage> {
  OrganizationCubit? _cubit;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _cubit ??= OrganizationCubit(
      repository: context.read<OrganizationRepository>(),
    )..loadCompanies();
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
      header: Row(
        children: [
          Expanded(
            child: Text(
              l10n.appName,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          Flexible(
            child: TextButton(
              onPressed: () {
                context.read<SessionBloc>().add(const SessionSignedOut());
                context.go('/');
              },
              child: Text(l10n.signOut, overflow: TextOverflow.ellipsis),
            ),
          ),
        ],
      ),
      body: BlocBuilder<OrganizationCubit, OrganizationState>(
        bloc: _cubit,
        builder: (context, state) {
          if (state.loading) {
            return SystemStateView(
              kind: SystemStateKind.loading,
              title: l10n.loading,
              body: l10n.selectCompanySubtitle,
            );
          }
          if (state.error != null) {
            final error = state.error;
            return SystemStateView(
              kind: SystemStateKind.error,
              title: l10n.errorTitle,
              body: error is AppFailure && error.kind == FailureKind.config
                  ? l10n.configMissing
                  : l10n.errorTitle,
              actionLabel: l10n.retry,
              onAction: () => _cubit?.loadCompanies(),
            );
          }
          final companies = state.companies;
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
