import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/time/cairo_time.dart';
import '../../domain/period_models.dart';
import '../../domain/period_repository.dart';

class MonthClosurePage extends StatefulWidget {
  const MonthClosurePage({super.key, required this.companyId});
  final String companyId;

  @override
  State<MonthClosurePage> createState() => _MonthClosurePageState();
}

class _MonthClosurePageState extends State<MonthClosurePage> {
  late Future<List<PeriodCheck>> _future;

  @override
  void initState() {
    super.initState();
    _future = context.read<PeriodRepository>().check(widget.companyId, _month);
  }

  String get _month {
    return CairoTime.formatDate(DateTime.now().toUtc()).substring(0, 7);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AuroraScaffold(
      header: AuroraHeader(
        title: l10n.monthClosure,
        onBack: () => context.go('/manager/${widget.companyId}/more'),
      ),
      body: FutureBuilder<List<PeriodCheck>>(
        future: _future,
        builder: (context, snapshot) {
          if (!snapshot.hasData && !snapshot.hasError) {
            return SystemStateView(
              kind: SystemStateKind.loading,
              title: l10n.loading,
              body: l10n.monthClosure,
            );
          }
          if (snapshot.hasError) {
            return SystemStateView(
              kind: SystemStateKind.error,
              title: l10n.errorTitle,
              body: snapshot.error.toString(),
            );
          }
          final checks = snapshot.data ?? const [];
          final closed = checks.expand((c) => c.closedMonths).toList();
          return ListView(
            children: [
              for (final check in checks) ...[
                GlassCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(check.branchName),
                      Text(check.monthLabel),
                      if (!check.ready) ...[
                        Text(l10n.openCases(check.blockers.length)),
                        Text(l10n.resolveBeforeClose),
                        for (final blocker in check.blockers) Text(blocker),
                        TextButton(
                          onPressed: () =>
                              context.go('/manager/${widget.companyId}/alerts'),
                          child: Text(l10n.reviewUnresolved),
                        ),
                        PrimaryButton(
                          label: l10n.closeMonthDisabled,
                          onPressed: null,
                        ),
                      ] else
                        PrimaryButton(
                          label: l10n.reviewClosure,
                          onPressed: () => context.go(
                            '/manager/${widget.companyId}/periods/review?branchId=${check.branchId}&month=${check.monthLabel}',
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
              Text(l10n.closedMonthShortcut),
              Text(l10n.closedMonthShortcutHint),
              if (closed.isEmpty) Text(l10n.empty),
              for (final month in closed)
                ListTile(
                  title: Text('${month.monthLabel} • ${l10n.closed}'),
                  subtitle: Text(l10n.viewClosedMonth),
                  onTap: () => context.go(
                    '/manager/${widget.companyId}/periods/closed?branchId=${month.branchId}&month=${month.monthLabel}',
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
