import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/failure_l10n.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/time/cairo_time.dart';
import '../../domain/period_repository.dart';
import '../bloc/period_cubit.dart';
import '../period_blocker_text.dart';

class MonthClosurePage extends StatefulWidget {
  const MonthClosurePage({super.key, required this.companyId});
  final String companyId;

  @override
  State<MonthClosurePage> createState() => _MonthClosurePageState();
}

class _MonthClosurePageState extends State<MonthClosurePage> {
  PeriodCubit? _cubit;
  late String _month;

  @override
  void initState() {
    super.initState();
    _month = CairoTime.formatDate(DateTime.now().toUtc()).substring(0, 7);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _cubit ??= PeriodCubit(
      repository: context.read<PeriodRepository>(),
      companyId: widget.companyId,
    )..check(_month);
  }

  @override
  void dispose() {
    _cubit?.close();
    super.dispose();
  }

  List<String> get _months {
    final now = CairoTime.formatDate(DateTime.now().toUtc());
    final year = int.parse(now.substring(0, 4));
    final month = int.parse(now.substring(5, 7));
    return [
      for (var i = 0; i < 12; i++)
        () {
          final date = DateTime.utc(year, month - i, 1);
          return '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}';
        }(),
    ];
  }

  void _selectMonth(String month) {
    setState(() {
      _month = month;
      _cubit?.check(month);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AuroraScaffold(
      header: AuroraHeader(
        title: l10n.monthClosure,
        onBack: () => context.go('/manager/${widget.companyId}/more'),
      ),
      body: BlocBuilder<PeriodCubit, PeriodState>(
        bloc: _cubit,
        builder: (context, snapshot) {
          if (snapshot.loading && snapshot.checks.isEmpty) {
            return SystemStateView(
              kind: SystemStateKind.loading,
              title: l10n.loading,
              body: l10n.monthClosure,
            );
          }
          if (snapshot.error != null) {
            return SystemStateView(
              kind: SystemStateKind.error,
              title: l10n.errorTitle,
              body: localizeFailure(context, snapshot.error),
            );
          }
          final checks = snapshot.checks;
          final closed = checks.expand((c) => c.closedMonths).toList();
          return ListView(
            children: [
              Wrap(
                spacing: 8,
                children: [
                  for (final month in _months)
                    ChoiceChip(
                      label: Text(month),
                      selected: month == _month,
                      onSelected: (_) => _selectMonth(month),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              for (final check in checks) ...[
                GlassCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(check.branchName),
                      Text(check.monthLabel),
                      if (check.closedMonths.isNotEmpty) ...[
                        Text(l10n.closed),
                        TextButton(
                          onPressed: () => context.go(
                            '/manager/${widget.companyId}/periods/closed?branchId=${check.branchId}&month=${check.monthLabel}',
                          ),
                          child: Text(l10n.viewClosedMonth),
                        ),
                      ] else if (!check.ready) ...[
                        Text(l10n.openCases(check.blockers.length)),
                        Text(l10n.resolveBeforeClose),
                        for (final blocker in check.blockers)
                          Text(formatPeriodBlocker(l10n, blocker)),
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
