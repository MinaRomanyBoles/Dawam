import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/network/app_failure.dart';
import '../../domain/period_models.dart';
import '../../domain/period_repository.dart';

class ReviewClosurePage extends StatefulWidget {
  const ReviewClosurePage({
    super.key,
    required this.companyId,
    required this.branchId,
    required this.month,
  });

  final String companyId;
  final String branchId;
  final String month;

  @override
  State<ReviewClosurePage> createState() => _ReviewClosurePageState();
}

class _ReviewClosurePageState extends State<ReviewClosurePage> {
  bool _busy = false;
  String? _error;
  PeriodCheck? _check;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final checks = await context.read<PeriodRepository>().check(
        widget.companyId,
        widget.month,
      );
      PeriodCheck? match;
      for (final item in checks) {
        if (item.branchId == widget.branchId) {
          match = item;
          break;
        }
      }
      if (!mounted) return;
      setState(() => _check = match);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  Future<void> _close() async {
    setState(() => _busy = true);
    try {
      final previewVersion = _check?.previewVersion;
      if (previewVersion == null) {
        throw const AppFailure(
          FailureKind.server,
          'Period preview is missing.',
          code: 'period_missing',
        );
      }
      await context.read<PeriodRepository>().close(
        companyId: widget.companyId,
        branchId: widget.branchId,
        month: widget.month,
        previewVersion: previewVersion,
      );
      if (mounted) {
        context.go(
          '/manager/${widget.companyId}/periods/closed?branchId=${widget.branchId}&month=${widget.month}',
        );
      }
    } on AppFailure catch (failure) {
      setState(() => _error = failure.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final check = _check;
    return AuroraScaffold(
      header: AuroraHeader(
        title: l10n.reviewClosure,
        onBack: () => context.go('/manager/${widget.companyId}/periods'),
      ),
      body: ListView(
        children: [
          Text(
            l10n.checklistTitle,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          if (check == null)
            Text(l10n.loading)
          else if (check.ready)
            Text(l10n.shiftsComplete)
          else
            for (final blocker in check.blockers) Text(blocker),
          if (_error != null) Text(_error!),
        ],
      ),
      footer: Column(
        children: [
          PrimaryButton(
            label: l10n.confirmMonthClosure,
            busy: _busy,
            onPressed: check?.ready == true ? _close : null,
          ),
          TextButton(
            onPressed: () => context.go('/manager/${widget.companyId}/periods'),
            child: Text(l10n.cancel),
          ),
        ],
      ),
    );
  }
}
