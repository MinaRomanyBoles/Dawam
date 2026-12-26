import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/company_flow_coordinator.dart';
import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/design/manager_nav.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/time/cairo_time.dart';
import '../../domain/dashboard_models.dart';
import '../../domain/dashboard_repository.dart';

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

  @override
  void initState() {
    super.initState();
    _load();
    _poll = Timer.periodic(const Duration(seconds: 60), (_) => _load());
  }

  @override
  void didUpdateWidget(covariant DashboardPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.companyId != widget.companyId) {
      _data = null;
      _error = null;
      _load();
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final coordinator = context.read<CompanyFlowCoordinator>();
    final started = coordinator.generation;
    try {
      final data = await context.read<DashboardRepository>().read(
        widget.companyId,
      );
      final accepted = coordinator.acceptIfCurrent(
        companyId: widget.companyId,
        startedGeneration: started,
        value: data,
      );
      if (!mounted || accepted == null) {
        return;
      }
      setState(() {
        _data = accepted;
        _error = null;
      });
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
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
              body: _error.toString(),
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
                Text('${_data!.companyName} / ${_data!.branchName}'),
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
                    subtitle: Text(item.label),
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
