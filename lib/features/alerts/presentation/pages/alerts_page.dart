import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/failure_l10n.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../organizations/domain/organization_repository.dart';
import '../../domain/alerts_repository.dart';
import '../bloc/alerts_cubit.dart';

class AlertsPage extends StatefulWidget {
  const AlertsPage({super.key, required this.companyId});
  final String companyId;

  @override
  State<AlertsPage> createState() => _AlertsPageState();
}

class _AlertsPageState extends State<AlertsPage> {
  AlertsCubit? _cubit;
  Timer? _poll;
  String? _branchId;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_cubit != null) {
      return;
    }
    _cubit = AlertsCubit(
      repository: context.read<AlertsRepository>(),
      companyId: widget.companyId,
      organizationRepository: context.read<OrganizationRepository>(),
    )..load();
    _poll = Timer.periodic(const Duration(seconds: 60), (_) {
      _cubit?.load(branchId: _branchId);
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    _cubit?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AuroraScaffold(
      header: AuroraHeader(
        title: l10n.alerts,
        onBack: () => context.go('/manager/${widget.companyId}'),
      ),
      body: BlocBuilder<AlertsCubit, AlertsState>(
        bloc: _cubit,
        builder: (context, snapshot) {
          if (snapshot.loading &&
              snapshot.items.isEmpty &&
              snapshot.error == null) {
            return SystemStateView(
              kind: SystemStateKind.loading,
              title: l10n.loading,
              body: l10n.alerts,
            );
          }
          if (snapshot.error != null) {
            return SystemStateView(
              kind: SystemStateKind.error,
              title: l10n.errorTitle,
              body: localizeFailure(context, snapshot.error),
            );
          }
          return ListView(
            children: [
              DropdownButtonFormField<String?>(
                // ignore: deprecated_member_use
                value: _branchId,
                isExpanded: true,
                decoration: InputDecoration(labelText: l10n.branch),
                items: [
                  DropdownMenuItem<String?>(
                    value: null,
                    child: Text(l10n.allBranches),
                  ),
                  for (final branch in snapshot.branches)
                    DropdownMenuItem<String?>(
                      value: branch.id,
                      child: Text(branch.name),
                    ),
                ],
                onChanged: (value) {
                  setState(() => _branchId = value);
                  _cubit?.load(branchId: value);
                },
              ),
              const SizedBox(height: 12),
              if (snapshot.items.isEmpty)
                SystemStateView(
                  kind: SystemStateKind.empty,
                  title: l10n.empty,
                  body: l10n.alerts,
                )
              else ...[
                Text(l10n.pendingCount(snapshot.items.length)),
                for (final alert in snapshot.items)
                  ListTile(
                    title: Text(_alertLabel(context, alert.kind)),
                    subtitle: Text(
                      alert.detail.trim().isEmpty
                          ? _alertLabel(context, alert.kind)
                          : alert.detail,
                    ),
                    onTap: alert.reviewId == null
                        ? null
                        : () => context.go(
                            '/manager/${widget.companyId}/reviews/${alert.reviewId}',
                          ),
                  ),
              ],
            ],
          );
        },
      ),
    );
  }

  String _alertLabel(BuildContext context, String kind) {
    final l10n = context.l10n;
    return switch (kind) {
      'missing_out' => l10n.blockerMissingOut,
      'missing_in' => l10n.blockerMissingIn,
      'missing_schedule' => l10n.blockerMissingSchedule,
      'late_manual' => l10n.late,
      'session_ending' => l10n.sessionEnd,
      'transfer_blocked' => l10n.transferBlocked,
      _ => l10n.alerts,
    };
  }
}
