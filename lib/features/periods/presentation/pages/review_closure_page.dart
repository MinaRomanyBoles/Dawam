import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/failure_l10n.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/network/app_failure.dart';
import '../../domain/period_models.dart';
import '../../domain/period_repository.dart';
import '../bloc/period_cubit.dart';
import '../period_blocker_text.dart';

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
  PeriodCubit? _cubit;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _cubit ??= PeriodCubit(
      repository: context.read<PeriodRepository>(),
      companyId: widget.companyId,
    );
    if (!_started) {
      _started = true;
      _load();
    }
  }

  @override
  void dispose() {
    _cubit?.close();
    super.dispose();
  }

  Future<void> _load({String? preserveError}) async {
    try {
      await _cubit!.check(widget.month);
      final checks = _cubit!.state.checks;
      PeriodCheck? match;
      for (final item in checks) {
        if (item.branchId == widget.branchId) {
          match = item;
          break;
        }
      }
      if (!mounted) return;
      setState(() {
        _check = match;
        if (preserveError != null) {
          _error = preserveError;
        }
      });
    } on AppFailure catch (failure) {
      if (!mounted) return;
      setState(() => _error = localizeFailure(context, failure));
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = context.l10n.errorTitle);
    }
  }

  Future<void> _close() async {
    if (_busy) return;
    final previewVersion = _check?.previewVersion;
    if (previewVersion == null) {
      setState(() => _error = context.l10n.errorTitle);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _cubit!.closeMonth(
        branchId: widget.branchId,
        month: widget.month,
        previewVersion: previewVersion,
      );
      if (!mounted) return;
      context.go(
        '/manager/${widget.companyId}/periods/closed?branchId=${widget.branchId}&month=${widget.month}',
      );
    } on AppFailure catch (failure) {
      if (!mounted) return;
      final l10n = context.l10n;
      final message = switch (failure.code) {
        'already_closed' || 'period_closed' => l10n.monthAlreadyClosed,
        'version_conflict' => l10n.versionConflict,
        'close_blocked' => l10n.closeBlockedSummary,
        _ => l10n.errorTitle,
      };
      setState(() => _error = message);
      if (failure.code == 'close_blocked' ||
          failure.code == 'version_conflict' ||
          failure.code == 'already_closed' ||
          failure.code == 'period_closed') {
        await _load(preserveError: message);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = context.l10n.errorTitle);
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
            for (final blocker in check.blockers)
              Text(formatPeriodBlocker(l10n, blocker)),
          if (_error != null) Text(_error!),
        ],
      ),
      footer: Column(
        children: [
          PrimaryButton(
            label: l10n.confirmMonthClosure,
            busy: _busy,
            onPressed: check?.ready == true && !_busy ? _close : null,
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
