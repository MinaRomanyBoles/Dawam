import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/network/app_failure.dart';
import '../../domain/period_models.dart';
import '../../domain/period_repository.dart';

class ClosedMonthPage extends StatefulWidget {
  const ClosedMonthPage({
    super.key,
    required this.companyId,
    required this.branchId,
    required this.month,
  });

  final String companyId;
  final String branchId;
  final String month;

  @override
  State<ClosedMonthPage> createState() => _ClosedMonthPageState();
}

class _ClosedMonthPageState extends State<ClosedMonthPage> {
  late Future<ClosedMonthSummary> _future;
  final _reason = TextEditingController();
  String? _error;

  @override
  void initState() {
    super.initState();
    _future = context.read<PeriodRepository>().closedRecord(
      companyId: widget.companyId,
      branchId: widget.branchId,
      month: widget.month,
    );
  }

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AuroraScaffold(
      header: AuroraHeader(
        title: l10n.closedMonthRecord,
        onBack: () => context.go('/manager/${widget.companyId}/periods'),
      ),
      body: FutureBuilder<ClosedMonthSummary>(
        future: _future,
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return SystemStateView(
              kind: snapshot.hasError
                  ? SystemStateKind.error
                  : SystemStateKind.loading,
              title: snapshot.hasError ? l10n.errorTitle : l10n.loading,
              body: snapshot.error?.toString() ?? l10n.closedMonthRecord,
            );
          }
          final record = snapshot.data!;
          return ListView(
            children: [
              StatusBadge(
                label: l10n.closed,
                color: Theme.of(context).colorScheme.primary,
                background: Theme.of(context).colorScheme.primaryContainer,
              ),
              Text(record.monthLabel),
              Text('${l10n.closedBy}: ${record.closedBy}'),
              Text(l10n.closedOn),
              LtrText(record.closedAt.toIso8601String()),
              Text('${record.employeeCount} • ${record.punchCount}'),
              Text(l10n.reopenHint),
              AuroraField(label: l10n.reopenReason, controller: _reason),
              if (_error != null) Text(_error!),
            ],
          );
        },
      ),
      footer: PrimaryButton(
        label: l10n.reopenMonth,
        onPressed: () async {
          if (_reason.text.trim().isEmpty) {
            setState(() => _error = l10n.requiredField);
            return;
          }
          try {
            await context.read<PeriodRepository>().reopen(
              companyId: widget.companyId,
              branchId: widget.branchId,
              month: widget.month,
              reason: _reason.text.trim(),
            );
            if (context.mounted) {
              context.go('/manager/${widget.companyId}/periods');
            }
          } on AppFailure catch (failure) {
            setState(() => _error = failure.message);
          }
        },
      ),
    );
  }
}
