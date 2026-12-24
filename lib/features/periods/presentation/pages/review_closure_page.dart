import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/network/app_failure.dart';
import '../../domain/period_repository.dart';

class ReviewClosurePage extends StatefulWidget {
  const ReviewClosurePage({
    super.key,
    required this.companyId,
    required this.branchId,
  });

  final String companyId;
  final String branchId;

  @override
  State<ReviewClosurePage> createState() => _ReviewClosurePageState();
}

class _ReviewClosurePageState extends State<ReviewClosurePage> {
  bool _busy = false;
  String? _error;

  String get _month {
    final now = DateTime.now();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}';
  }

  Future<void> _close() async {
    setState(() => _busy = true);
    try {
      await context.read<PeriodRepository>().close(
        companyId: widget.companyId,
        branchId: widget.branchId,
        month: _month,
      );
      if (mounted) {
        context.go(
          '/manager/${widget.companyId}/periods/closed?branchId=${widget.branchId}&month=$_month',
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
          Text(l10n.shiftsComplete),
          Text(l10n.noMissingExits),
          Text(l10n.lateDecisionsResolved),
          Text(l10n.noOpenPeriods),
          if (_error != null) Text(_error!),
        ],
      ),
      footer: Column(
        children: [
          PrimaryButton(
            label: l10n.confirmMonthClosure,
            busy: _busy,
            onPressed: _close,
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
