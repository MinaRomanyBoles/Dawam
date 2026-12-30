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
  final _reason = TextEditingController();
  ClosedMonthSummary? _record;
  bool _loading = true;
  bool _busy = false;
  String? _loadError;
  String? _error;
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
    _reason.dispose();
    super.dispose();
  }

  Future<void> _load({String? preserveBanner}) async {
    setState(() {
      _loading = true;
      _loadError = null;
      _error = preserveBanner;
    });
    try {
      final record = await _cubit!.loadClosed(
        branchId: widget.branchId,
        month: widget.month,
      );
      if (record == null) {
        if (!mounted) return;
        setState(() {
          _record = null;
          _loadError = localizeFailure(context, _cubit?.state.error);
          _loading = false;
        });
        return;
      }
      if (!mounted) return;
      setState(() {
        _record = record;
        _loading = false;
      });
    } on AppFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _record = null;
        _loadError = localizeFailure(context, failure);
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _record = null;
        _loadError = context.l10n.errorTitle;
        _loading = false;
      });
    }
  }

  Future<void> _reopen() async {
    if (_busy || _loading) return;
    final record = _record;
    final closureId = record?.closureId;
    final revision = record?.revision;
    if (record == null ||
        closureId == null ||
        closureId.isEmpty ||
        revision == null ||
        revision <= 0) {
      return;
    }
    final reason = _reason.text.trim();
    if (reason.isEmpty) {
      setState(() => _error = context.l10n.requiredField);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _cubit!.reopen(
        branchId: widget.branchId,
        month: widget.month,
        closureId: closureId,
        expectedRevision: revision,
        reason: reason,
      );
      if (!mounted) return;
      context.go('/manager/${widget.companyId}/periods');
    } on AppFailure catch (failure) {
      if (!mounted) return;
      if (failure.code == 'closure_stale' ||
          failure.code == 'closure_inactive') {
        _reason.clear();
        setState(() => _busy = false);
        await _load(preserveBanner: context.l10n.closureStaleReload);
        return;
      }
      setState(() => _error = localizeFailure(context, failure));
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = context.l10n.errorTitle);
    } finally {
      if (mounted && _busy) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final record = _record;
    final canReopen =
        !_loading &&
        !_busy &&
        record != null &&
        (record.closureId?.isNotEmpty ?? false) &&
        (record.revision ?? 0) > 0;

    return AuroraScaffold(
      header: AuroraHeader(
        title: l10n.closedMonthRecord,
        onBack: () => context.go('/manager/${widget.companyId}/periods'),
      ),
      body: _loading
          ? SystemStateView(
              kind: SystemStateKind.loading,
              title: l10n.loading,
              body: l10n.closedMonthRecord,
            )
          : _loadError != null || record == null
          ? SystemStateView(
              kind: SystemStateKind.error,
              title: l10n.errorTitle,
              body: _loadError ?? l10n.closedMonthRecord,
              actionLabel: l10n.retry,
              onAction: _load,
            )
          : ListView(
              children: [
                StatusBadge(
                  label: l10n.closed,
                  color: Theme.of(context).colorScheme.primary,
                  background: Theme.of(context).colorScheme.primaryContainer,
                ),
                Text(record.monthLabel),
                if (record.revision != null)
                  Text(l10n.closureRevision(record.revision!)),
                Text('${l10n.closedBy}: ${record.closedBy}'),
                Text(l10n.closedOn),
                LtrText(record.closedAt.toIso8601String()),
                Text('${record.employeeCount} • ${record.punchCount}'),
                Text(l10n.reopenHint),
                AuroraField(label: l10n.reopenReason, controller: _reason),
                if (_error != null) Text(_error!),
              ],
            ),
      footer: PrimaryButton(
        label: l10n.reopenMonth,
        busy: _busy,
        onPressed: canReopen ? _reopen : null,
      ),
    );
  }
}
