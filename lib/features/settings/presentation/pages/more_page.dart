import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/design/manager_nav.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../auth/presentation/bloc/session_bloc.dart';
import '../../../organizations/domain/organization_repository.dart';

class MorePage extends StatefulWidget {
  const MorePage({super.key, required this.companyId});
  final String companyId;

  @override
  State<MorePage> createState() => _MorePageState();
}

class _MorePageState extends State<MorePage> {
  List<({String id, String name})> _branches = const [];
  String? _branchId;

  @override
  void initState() {
    super.initState();
    context
        .read<OrganizationRepository>()
        .listBranches(widget.companyId)
        .then((branches) {
          if (mounted && branches.isNotEmpty) {
            setState(() {
              _branches = [
                for (final branch in branches)
                  (id: branch.id, name: branch.name),
              ];
              _branchId = branches.first.id;
            });
          }
        })
        .catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final sessionBranch = _branchId ?? 'default';
    return AuroraScaffold(
      header: AuroraHeader(title: l10n.moreTitle),
      bottomNavigationBar: ManagerNavBar(companyId: widget.companyId, index: 3),
      body: ListView(
        children: [
          Text(l10n.administration),
          ListTile(
            title: Text(l10n.companiesBranches),
            onTap: () => context.go('/manager/${widget.companyId}/org'),
          ),
          ListTile(
            title: Text(l10n.workSchedules),
            onTap: () => context.go('/manager/${widget.companyId}/schedules'),
          ),
          ListTile(
            title: Text(l10n.leaveMissions),
            onTap: () => context.go('/manager/${widget.companyId}/exceptions'),
          ),
          if (_branches.length > 1)
            DropdownButtonFormField<String>(
              // ignore: deprecated_member_use
              value: _branchId,
              decoration: InputDecoration(labelText: l10n.branch),
              items: [
                for (final branch in _branches)
                  DropdownMenuItem(value: branch.id, child: Text(branch.name)),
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
            onTap: () => context.go('/manager/${widget.companyId}/settings'),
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
  }
}
