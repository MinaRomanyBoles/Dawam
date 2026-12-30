import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/design/manager_nav.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../auth/presentation/bloc/session_bloc.dart';
import '../../../organizations/domain/organization_repository.dart';
import '../../../organizations/presentation/bloc/organization_cubit.dart';

class MorePage extends StatefulWidget {
  const MorePage({super.key, required this.companyId});
  final String companyId;

  @override
  State<MorePage> createState() => _MorePageState();
}

class _MorePageState extends State<MorePage> {
  OrganizationCubit? _cubit;
  String? _branchId;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _cubit ??= OrganizationCubit(
      repository: context.read<OrganizationRepository>(),
      companyId: widget.companyId,
    )..load();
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
      header: AuroraHeader(title: l10n.moreTitle),
      bottomNavigationBar: ManagerNavBar(companyId: widget.companyId, index: 3),
      body: BlocBuilder<OrganizationCubit, OrganizationState>(
        bloc: _cubit,
        builder: (context, state) {
          final branches = state.branches;
          final selectedBranchId =
              _branchId ?? (branches.isEmpty ? null : branches.first.id);
          final sessionBranch = selectedBranchId ?? 'default';
          return Material(
            color: Colors.transparent,
            child: ListView(
              children: [
              Text(l10n.administration),
              ListTile(
                leading: const Icon(Icons.history),
                title: Text(l10n.activityLog),
                subtitle: Text(l10n.activityLogDescription),
                onTap: () =>
                    context.go('/manager/${widget.companyId}/activity-log'),
              ),
              ListTile(
                title: Text(l10n.companiesBranches),
                onTap: () => context.go('/manager/${widget.companyId}/org'),
              ),
              ListTile(
                title: Text(l10n.workSchedules),
                onTap: () =>
                    context.go('/manager/${widget.companyId}/schedules'),
              ),
              ListTile(
                title: Text(l10n.leaveMissions),
                onTap: () =>
                    context.go('/manager/${widget.companyId}/exceptions'),
              ),
              if (branches.length > 1)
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
                  onChanged: (value) => setState(() => _branchId = value),
                ),
              ListTile(
                title: Text(l10n.branchSession),
                onTap: () => context.go(
                  '/manager/${widget.companyId}/sessions/$sessionBranch',
                ),
              ),
              ListTile(
                title: Text(l10n.monthClosure),
                onTap: () => context.go('/manager/${widget.companyId}/periods'),
              ),
              ListTile(
                title: Text(l10n.languageSettings),
                onTap: () =>
                    context.go('/manager/${widget.companyId}/settings'),
              ),
              ListTile(
                title: Text(l10n.switchCompany),
                onTap: () => context.go('/manager/companies'),
              ),
              ListTile(
                title: Text(l10n.signOut),
                onTap: () {
                  context.read<SessionBloc>().add(const SessionSignedOut());
                  context.go('/');
                },
              ),
              ],
            ),
          );
        },
      ),
    );
  }
}
