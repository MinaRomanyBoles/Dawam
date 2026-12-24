import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/design/manager_nav.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/time/cairo_time.dart';
import '../../domain/report_models.dart';
import '../../domain/report_repository.dart';

class ReportsPage extends StatefulWidget {
  const ReportsPage({super.key, required this.companyId});
  final String companyId;

  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  ReportFilters _filters = const ReportFilters();
  ReportRun? _last;
  Object? _error;
  bool _loading = true;
  bool _refreshing = false;
  String? _refreshError;

  @override
  void initState() {
    super.initState();
    _loadLast();
  }

  Future<void> _loadLast() async {
    try {
      final last = await context.read<ReportRepository>().readLast(
        widget.companyId,
        _filters,
      );
      setState(() {
        _last = last;
        _loading = false;
      });
    } catch (error) {
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  Future<void> _refresh() async {
    setState(() {
      _refreshing = true;
      _refreshError = null;
    });
    try {
      final run = await context.read<ReportRepository>().refresh(
        widget.companyId,
        _filters,
      );
      setState(() => _last = run);
      if (mounted) {
        context.go('/manager/${widget.companyId}/reports/result');
      }
    } catch (error) {
      setState(() => _refreshError = context.l10n.refreshFailedKeepLast);
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AuroraScaffold(
      header: AuroraHeader(title: l10n.reportsTitle),
      bottomNavigationBar: ManagerNavBar(companyId: widget.companyId, index: 2),
      body: _loading
          ? SystemStateView(
              kind: SystemStateKind.loading,
              title: l10n.loading,
              body: l10n.reportsTitle,
            )
          : _error != null
          ? SystemStateView(
              kind: SystemStateKind.error,
              title: l10n.errorTitle,
              body: _error.toString(),
            )
          : ListView(
              children: [
                Wrap(
                  spacing: 8,
                  children: [
                    for (final kind in const ['daily', 'movements', 'summary'])
                      ChoiceChip(
                        label: Text(
                          kind == 'daily'
                              ? l10n.daily
                              : kind == 'movements'
                              ? l10n.movements
                              : l10n.summary,
                        ),
                        selected: _filters.kind == kind,
                        onSelected: (_) {
                          setState(() {
                            _filters = ReportFilters(kind: kind);
                            _loading = true;
                          });
                          _loadLast();
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                if (_last == null)
                  SystemStateView(
                    kind: SystemStateKind.empty,
                    title: l10n.noSavedResult,
                    body: l10n.emptyReportBody,
                  )
                else ...[
                  if (_last!.stale) Text(l10n.staleReport),
                  Text(
                    l10n.lastComputed(CairoTime.formatHm(_last!.calculatedAt)),
                  ),
                  TextButton(
                    onPressed: () => context.go(
                      '/manager/${widget.companyId}/reports/result',
                    ),
                    child: Text(l10n.reportResults),
                  ),
                ],
                if (_refreshError != null) Text(_refreshError!),
                TextButton(
                  onPressed: () =>
                      context.go('/manager/${widget.companyId}/periods'),
                  child: Text(l10n.closeMonth),
                ),
              ],
            ),
      footer: PrimaryButton(
        label: l10n.refreshReport,
        busy: _refreshing,
        onPressed: _refresh,
      ),
    );
  }
}
