import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/l10n.dart';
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

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_cubit != null) {
      return;
    }
    _cubit = AlertsCubit(
      repository: context.read<AlertsRepository>(),
      companyId: widget.companyId,
    )..load();
    _poll = Timer.periodic(const Duration(seconds: 60), (_) {
      _cubit?.load();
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
              body: l10n.errorTitle,
            );
          }
          final alerts = snapshot.items;
          if (alerts.isEmpty) {
            return SystemStateView(
              kind: SystemStateKind.empty,
              title: l10n.empty,
              body: l10n.alerts,
            );
          }
          return ListView(
            children: [
              Text(l10n.pendingCount(alerts.length)),
              for (final alert in alerts)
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
      _ => l10n.alerts,
    };
  }
}
