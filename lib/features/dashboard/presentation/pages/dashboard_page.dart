import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/company_flow_coordinator.dart';
import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/design/manager_nav.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/time/cairo_time.dart';
import '../../../../core/l10n/failure_l10n.dart';
import '../../../organizations/domain/org_models.dart';
import '../../../organizations/domain/organization_repository.dart';
import '../../../organizations/presentation/bloc/organization_cubit.dart';
import '../../domain/dashboard_models.dart';
import '../../domain/dashboard_repository.dart';
import '../bloc/dashboard_cubit.dart';

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key, required this.companyId});
  final String companyId;

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  DashboardSnapshot? _data;
  Object? _error;
  Timer? _poll;
  String? _branchId;
  List<BranchSummary> _branches = const [];
  DashboardCubit? _cubit;
  OrganizationCubit? _orgCubit;

  @override
  void initState() {
    super.initState();
    _poll = Timer.periodic(const Duration(seconds: 60), (_) => _load());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _cubit ??= DashboardCubit(
      repository: context.read<DashboardRepository>(),
      coordinator: context.read<CompanyFlowCoordinator>(),
      companyId: widget.companyId,
    );
    _orgCubit ??= OrganizationCubit(
      repository: context.read<OrganizationRepository>(),
      companyId: widget.companyId,
    );
    _loadBranches();
    _load();
  }

  Future<void> _loadBranches() async {
    final cubit = _orgCubit;
    if (cubit == null) {
      return;
    }
    await cubit.load();
    if (mounted && cubit == _orgCubit) {
      setState(() => _branches = cubit.state.branches);
    }
  }

  @override
  void didUpdateWidget(covariant DashboardPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.companyId != widget.companyId) {
      _data = null;
      _error = null;
      _branchId = null;
      _cubit?.close();
      _cubit = DashboardCubit(
        repository: context.read<DashboardRepository>(),
        coordinator: context.read<CompanyFlowCoordinator>(),
        companyId: widget.companyId,
      );
      _orgCubit?.close();
      _orgCubit = OrganizationCubit(
        repository: context.read<OrganizationRepository>(),
        companyId: widget.companyId,
      );
      _loadBranches();
      _load();
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    _cubit?.close();
    _orgCubit?.close();
    super.dispose();
  }

  Future<void> _load() async {
    final cubit = _cubit;
    if (cubit == null) {
      return;
    }
    await cubit.load(branchId: _branchId);
    if (!mounted || cubit != _cubit) {
      return;
    }
    setState(() {
      _data = cubit.state.data;
      _error = cubit.state.error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AuroraScaffold(
      header: Row(
        children: [
          Expanded(
            child: Text(
              _data == null
                  ? l10n.home
                  : l10n.dashboardHello(_data!.managerName),
              style: Theme.of(context).textTheme.headlineSmall,
            ),
          ),
          IconButton(
            tooltip: l10n.alerts,
            onPressed: () => context.go('/manager/${widget.companyId}/alerts'),
            icon: Badge(
              isLabelVisible: (_data?.alertCount ?? 0) > 0,
              label: Text('${_data?.alertCount ?? 0}'),
              child: const Icon(Icons.notifications_outlined),
            ),
          ),
        ],
      ),
      bottomNavigationBar: ManagerNavBar(companyId: widget.companyId, index: 0),
      body: _error != null
          ? SystemStateView(
              kind: SystemStateKind.error,
              title: l10n.errorTitle,
              body: localizeFailure(context, _error),
              actionLabel: l10n.retry,
              onAction: _load,
            )
          : _data == null
          ? SystemStateView(
              kind: SystemStateKind.loading,
              title: l10n.loading,
              body: l10n.dailySummary,
            )
          : ListView(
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
                    for (final branch in _branches)
                      DropdownMenuItem<String?>(
                        value: branch.id,
                        child: Text(branch.name),
                      ),
                  ],
                  onChanged: (value) {
                    setState(() => _branchId = value);
                    _load();
                  },
                ),
                Text(
                  '${_data!.companyName} / ${_branchId == null ? context.l10n.allBranches : _data!.branchName}',
                ),
                Text(l10n.lastSync),
                LtrText(CairoTime.formatHm(_data!.updatedAt)),
                const SizedBox(height: 12),
                Row(
                  children: [
                    _metric(l10n.present, _data!.present),
                    _metric(l10n.absent, _data!.absent),
                    _metric(l10n.incomplete, _data!.incomplete),
                  ],
                ),
                const SizedBox(height: 16),
                GlassCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l10n.needsReview(_data!.reviewCount)),
                      Text(l10n.needsReviewBody),
                      TextButton(
                        onPressed: () =>
                            context.go('/manager/${widget.companyId}/alerts'),
                        child: Text(l10n.reviewMovements),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Text(l10n.recentActivity),
                if (_data!.recent.isEmpty) Text(l10n.empty),
                for (final item in _data!.recent)
                  ListTile(
                    title: Text(item.employeeName),
                    subtitle: Text(
                      item.label == 'IN'
                          ? l10n.checkIn
                          : item.label == 'OUT'
                          ? l10n.checkOut
                          : item.label,
                    ),
                    trailing: LtrText(item.timeHm),
                  ),
              ],
            ),
    );
  }

  Widget _metric(String label, int value) {
    return Expanded(
      child: GlassCard(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Text('$value', style: Theme.of(context).textTheme.headlineSmall),
            Text(label),
          ],
        ),
      ),
    );
  }
}
