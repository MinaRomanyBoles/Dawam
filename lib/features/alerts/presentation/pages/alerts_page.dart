import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/l10n.dart';
import '../../domain/alert_models.dart';
import '../../domain/alerts_repository.dart';

class AlertsPage extends StatefulWidget {
  const AlertsPage({super.key, required this.companyId});
  final String companyId;

  @override
  State<AlertsPage> createState() => _AlertsPageState();
}

class _AlertsPageState extends State<AlertsPage> {
  late Future<List<AlertItem>> _future;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _future = context.read<AlertsRepository>().list(widget.companyId);
    _poll = Timer.periodic(const Duration(seconds: 60), (_) {
      setState(() {
        _future = context.read<AlertsRepository>().list(widget.companyId);
      });
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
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
      body: FutureBuilder<List<AlertItem>>(
        future: _future,
        builder: (context, snapshot) {
          if (!snapshot.hasData && !snapshot.hasError) {
            return SystemStateView(
              kind: SystemStateKind.loading,
              title: l10n.loading,
              body: l10n.alerts,
            );
          }
          if (snapshot.hasError) {
            return SystemStateView(
              kind: SystemStateKind.error,
              title: l10n.errorTitle,
              body: l10n.reconnectToContinue,
              actionLabel: l10n.retry,
              onAction: () {
                setState(() {
                  _future = context
                      .read<AlertsRepository>()
                      .list(widget.companyId);
                });
              },
            );
          }
          final alerts = snapshot.data ?? const [];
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
                  title: Text(alert.title),
                  subtitle: Text(alert.detail),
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
}
