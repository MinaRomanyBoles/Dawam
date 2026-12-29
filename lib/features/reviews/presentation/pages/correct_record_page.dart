import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/network/app_failure.dart';
import '../../../../core/time/cairo_time.dart';
import '../../../../core/l10n/failure_l10n.dart';
import '../../domain/review_models.dart';
import '../../domain/review_repository.dart';
import '../bloc/review_cubit.dart';

class CorrectRecordPage extends StatefulWidget {
  const CorrectRecordPage({
    super.key,
    required this.companyId,
    required this.reviewId,
    this.punchId,
  });

  final String companyId;
  final String reviewId;
  final String? punchId;

  @override
  State<CorrectRecordPage> createState() => _CorrectRecordPageState();
}

class _CorrectRecordPageState extends State<CorrectRecordPage> {
  ReviewCubit? _cubit;
  ReviewDetail? _detail;
  Object? _loadError;
  bool _loading = true;
  final _exit = TextEditingController();
  final _lateMinutes = TextEditingController();
  final _reason = TextEditingController();
  DateTime? _localDate;
  Duration? _offset;
  String? _error;
  String? _savedCairo;
  bool _voided = false;
  String? _action;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_cubit != null) {
      return;
    }
    _cubit = ReviewCubit(repository: context.read<ReviewRepository>());
    _load();
  }

  Future<void> _load() async {
    final cubit = _cubit;
    if (cubit == null) {
      return;
    }
    if (widget.punchId == null) {
      await cubit.loadReview(widget.companyId, widget.reviewId);
    } else {
      await cubit.loadPunch(widget.companyId, widget.punchId!);
    }
    if (!mounted || cubit != _cubit) {
      return;
    }
    setState(() {
      _detail = cubit.state.detail;
      _loadError = cubit.state.error;
      _loading = cubit.state.loading;
    });
  }

  @override
  void dispose() {
    _exit.dispose();
    _lateMinutes.dispose();
    _reason.dispose();
    _cubit?.close();
    super.dispose();
  }

  String _dateLabel(DateTime date) {
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '${date.year}-$m-$d';
  }

  Future<void> _save(ReviewDetail detail) async {
    final l10n = context.l10n;
    if (detail.kind == 'late_manual') {
      if (_reason.text.trim().isEmpty || _lateMinutes.text.trim().isEmpty) {
        setState(() => _error = l10n.requiredField);
        return;
      }
      final minutes = int.tryParse(_lateMinutes.text.trim());
      if (minutes == null || minutes < 0) {
        setState(() => _error = l10n.requiredField);
        return;
      }
      try {
        await _cubit!.resolve(
          companyId: widget.companyId,
          reviewId: widget.reviewId,
          decision: {'late_us': minutes * 60 * 1000000},
          reason: _reason.text.trim(),
        );
        if (!mounted) return;
        context.go('/manager/${widget.companyId}/alerts');
      } on AppFailure catch (failure) {
        setState(() => _error = localizeFailure(context, failure));
      }
      return;
    }
    if (_reason.text.trim().isEmpty) {
      setState(() => _error = l10n.requiredField);
      return;
    }
    final voiding = _voided && detail.punchId != null;
    if (!voiding && _exit.text.trim().isEmpty) {
      setState(() => _error = l10n.requiredField);
      return;
    }
    final occurred = detail.occurredAtUtc;
    final localDate = voiding && occurred != null
        ? CairoTime.cairoDateOnly(occurred)
        : _localDate ??
              (detail.candidateLocalDates.length == 1
                  ? detail.candidateLocalDates.first
                  : null);
    if (localDate == null) {
      setState(() => _error = l10n.correctionDateRequired);
      return;
    }
    final hm = voiding && occurred != null
        ? CairoTime.formatHm(occurred)
        : _exit.text.trim();
    try {
      if (!voiding &&
          CairoTime.isNonexistentLocal(localDate: localDate, hm: hm)) {
        setState(() => _error = l10n.nonexistentLocalTime);
        return;
      }
      if (!voiding &&
          CairoTime.isRepeatedLocal(localDate: localDate, hm: hm) &&
          _offset == null) {
        setState(() => _error = l10n.repeatedLocalTime);
        return;
      }
      final utc = await _cubit!.amend(
        companyId: widget.companyId,
        reviewId: widget.reviewId,
        localDate: localDate,
        newExitHm: hm,
        chosenOffset: _offset,
        reason: _reason.text.trim(),
        expectedVersion: detail.version,
        preview: detail,
        voided: _voided,
        action: _action ?? detail.targetAction,
      );
      if (!mounted) return;
      setState(() {
        _savedCairo = '${CairoTime.formatDate(utc)} ${CairoTime.formatHm(utc)}';
        _error = null;
      });
      context.go('/manager/${widget.companyId}/alerts');
    } on CairoTimeException catch (error) {
      setState(() {
        _error = error.code == 'nonexistent_local_time'
            ? l10n.nonexistentLocalTime
            : error.code == 'repeated_local_time'
            ? l10n.repeatedLocalTime
            : l10n.requiredField;
      });
    } on AppFailure catch (failure) {
      setState(() {
        if (failure.kind == FailureKind.conflict &&
            failure.code == 'period_closed') {
          _error = l10n.periodClosed;
        } else if (failure.kind == FailureKind.conflict) {
          _error = l10n.versionConflict;
        } else {
          _error = localizeFailure(context, failure);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AuroraScaffold(
      header: AuroraHeader(
        title: l10n.correctRecord,
        onBack: () => context.go('/manager/${widget.companyId}/alerts'),
      ),
      body: Builder(
        builder: (context) {
          if (_loading || (_detail == null && _loadError == null)) {
            return SystemStateView(
              kind: SystemStateKind.loading,
              title: l10n.loading,
              body: l10n.correctRecord,
            );
          }
          if (_loadError != null || _detail == null) {
            return SystemStateView(
              kind: SystemStateKind.error,
              title: l10n.errorTitle,
              body: localizeFailure(context, _loadError),
            );
          }
          final detail = _detail!;
          if (detail.kind == 'missing_schedule') {
            return SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(detail.employeeName),
                  LtrText(detail.employeeCode),
                  Text(l10n.missingScheduleTitle),
                  Text(l10n.missingScheduleBody),
                  LtrText(detail.shiftLabel),
                ],
              ),
            );
          }
          if (detail.kind == 'late_manual') {
            return SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(detail.employeeName),
                  LtrText(detail.employeeCode),
                  Text(l10n.scheduledShift),
                  LtrText(detail.shiftLabel),
                  const SizedBox(height: 12),
                  AuroraField(
                    label: l10n.lateDecision,
                    controller: _lateMinutes,
                    keyboardType: TextInputType.number,
                    ltr: true,
                  ),
                  const SizedBox(height: 12),
                  AuroraField(
                    label: l10n.correctionReason,
                    controller: _reason,
                  ),
                  Text(l10n.auditHint),
                  if (_error != null) Text(_error!),
                ],
              ),
            );
          }
          final dates = detail.candidateLocalDates;
          final selected =
              _localDate ?? (dates.length == 1 ? dates.first : null);
          final typedHm = _exit.text.trim();
          final repeated =
              selected != null &&
              CairoTime.isCompleteHm(typedHm) &&
              CairoTime.isRepeatedLocal(localDate: selected, hm: typedHm);
          return SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(detail.employeeName),
                LtrText(detail.employeeCode),
                Text(l10n.scheduledShift),
                LtrText(detail.shiftLabel),
                Text(l10n.recordedCheckIn),
                LtrText(detail.checkInHm),
                Text(l10n.recordedCheckOut),
                LtrText(detail.checkOutHm ?? l10n.missing),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(l10n.voidMovement),
                  value: _voided,
                  onChanged: (value) => setState(() => _voided = value),
                ),
                Text(l10n.changeClassification),
                Wrap(
                  spacing: 8,
                  children: [
                    ChoiceChip(
                      label: Text(l10n.checkIn),
                      selected: (_action ?? detail.targetAction) == 'IN',
                      onSelected: (_) => setState(() => _action = 'IN'),
                    ),
                    ChoiceChip(
                      label: Text(l10n.checkOut),
                      selected: (_action ?? detail.targetAction) == 'OUT',
                      onSelected: (_) => setState(() => _action = 'OUT'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(l10n.correctionDate),
                if (dates.length > 1)
                  DropdownButton<DateTime>(
                    isExpanded: true,
                    value: selected,
                    hint: Text(l10n.correctionDateRequired),
                    items: [
                      for (final date in dates)
                        DropdownMenuItem(
                          value: date,
                          child: LtrText(_dateLabel(date)),
                        ),
                    ],
                    onChanged: (value) => setState(() {
                      _localDate = value;
                      _offset = null;
                    }),
                  )
                else if (selected != null)
                  LtrText(_dateLabel(selected)),
                if (selected != null) ...[
                  const SizedBox(height: 8),
                  Text(l10n.effectiveLocalDate),
                  LtrText(_dateLabel(selected)),
                ],
                const SizedBox(height: 12),
                AuroraField(
                  label: detail.kind == 'missing_in'
                      ? l10n.newEntryTime
                      : l10n.newExitTime,
                  controller: _exit,
                  ltr: true,
                  onChanged: (_) => setState(() => _offset = null),
                ),
                if (repeated) ...[
                  const SizedBox(height: 12),
                  Text(l10n.repeatedLocalTime),
                  ListTile(
                    title: Text(l10n.offsetDst),
                    selected: _offset == CairoTime.dstOffset,
                    leading: Icon(
                      _offset == CairoTime.dstOffset
                          ? Icons.radio_button_checked
                          : Icons.radio_button_off,
                    ),
                    onTap: () => setState(() => _offset = CairoTime.dstOffset),
                  ),
                  ListTile(
                    title: Text(l10n.offsetStandard),
                    selected: _offset == CairoTime.standardOffset,
                    leading: Icon(
                      _offset == CairoTime.standardOffset
                          ? Icons.radio_button_checked
                          : Icons.radio_button_off,
                    ),
                    onTap: () =>
                        setState(() => _offset = CairoTime.standardOffset),
                  ),
                ],
                const SizedBox(height: 12),
                AuroraField(label: l10n.correctionReason, controller: _reason),
                Text(l10n.auditHint),
                if (_savedCairo != null) LtrText(_savedCairo!),
              ],
            ),
          );
        },
      ),
      footer: Builder(
        builder: (context) {
          final detail = _detail;
          if (detail == null) {
            return const SizedBox.shrink();
          }
          if (detail.kind == 'missing_schedule') {
            return PrimaryButton(
              label: l10n.settleSchedule,
              onPressed: () =>
                  context.go('/manager/${widget.companyId}/schedules'),
            );
          }
          return Column(
            children: [
              if (_error != null) Text(_error!),
              PrimaryButton(
                label: detail.kind == 'late_manual'
                    ? l10n.saveLateDecision
                    : l10n.saveCorrection,
                onPressed: () => _save(detail),
              ),
            ],
          );
        },
      ),
    );
  }
}
