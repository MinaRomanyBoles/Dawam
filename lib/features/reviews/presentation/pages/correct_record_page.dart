import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/network/app_failure.dart';
import '../../../../core/time/cairo_time.dart';
import '../../domain/review_models.dart';
import '../../domain/review_repository.dart';

class CorrectRecordPage extends StatefulWidget {
  const CorrectRecordPage({
    super.key,
    required this.companyId,
    required this.reviewId,
  });

  final String companyId;
  final String reviewId;

  @override
  State<CorrectRecordPage> createState() => _CorrectRecordPageState();
}

class _CorrectRecordPageState extends State<CorrectRecordPage> {
  late Future<ReviewDetail> _future;
  final _exit = TextEditingController();
  final _lateMinutes = TextEditingController();
  final _reason = TextEditingController();
  DateTime? _localDate;
  Duration? _offset;
  String? _error;
  String? _savedCairo;

  @override
  void initState() {
    super.initState();
    _future = context.read<ReviewRepository>().load(
      widget.companyId,
      widget.reviewId,
    );
  }

  @override
  void dispose() {
    _exit.dispose();
    _lateMinutes.dispose();
    _reason.dispose();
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
        await context.read<ReviewRepository>().resolve(
          companyId: widget.companyId,
          reviewId: widget.reviewId,
          decision: {'late_us': minutes * 60 * 1000000},
          reason: _reason.text.trim(),
        );
        if (!mounted) return;
        context.go('/manager/${widget.companyId}/alerts');
      } on AppFailure catch (failure) {
        setState(() => _error = failure.message);
      }
      return;
    }
    if (_reason.text.trim().isEmpty || _exit.text.trim().isEmpty) {
      setState(() => _error = l10n.requiredField);
      return;
    }
    final localDate =
        _localDate ??
        (detail.candidateLocalDates.length == 1
            ? detail.candidateLocalDates.first
            : null);
    if (localDate == null) {
      setState(() => _error = l10n.correctionDateRequired);
      return;
    }
    try {
      if (CairoTime.isNonexistentLocal(
        localDate: localDate,
        hm: _exit.text.trim(),
      )) {
        setState(() => _error = l10n.nonexistentLocalTime);
        return;
      }
      if (CairoTime.isRepeatedLocal(
            localDate: localDate,
            hm: _exit.text.trim(),
          ) &&
          _offset == null) {
        setState(() => _error = l10n.repeatedLocalTime);
        return;
      }
      final utc = await context.read<ReviewRepository>().amend(
        companyId: widget.companyId,
        reviewId: widget.reviewId,
        localDate: localDate,
        newExitHm: _exit.text.trim(),
        chosenOffset: _offset,
        reason: _reason.text.trim(),
        expectedVersion: detail.version,
        preview: detail,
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
          _error = failure.message;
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
      body: FutureBuilder<ReviewDetail>(
        future: _future,
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return SystemStateView(
              kind: snapshot.hasError
                  ? SystemStateKind.error
                  : SystemStateKind.loading,
              title: snapshot.hasError ? l10n.errorTitle : l10n.loading,
              body: snapshot.error?.toString() ?? l10n.correctRecord,
            );
          }
          final detail = snapshot.data!;
          if (detail.kind == 'missing_schedule') {
            return ListView(
              children: [
                Text(detail.employeeName),
                LtrText(detail.employeeCode),
                Text(l10n.missingScheduleTitle),
                Text(l10n.missingScheduleBody),
                LtrText(detail.shiftLabel),
              ],
            );
          }
          if (detail.kind == 'late_manual') {
            return ListView(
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
                AuroraField(label: l10n.correctionReason, controller: _reason),
                Text(l10n.auditHint),
                if (_error != null) Text(_error!),
              ],
            );
          }
          final dates = detail.candidateLocalDates;
          final selected =
              _localDate ?? (dates.length == 1 ? dates.first : null);
          final repeated =
              selected != null &&
              _exit.text.trim().isNotEmpty &&
              CairoTime.isRepeatedLocal(
                localDate: selected,
                hm: _exit.text.trim(),
              );
          return ListView(
            children: [
              Text(detail.employeeName),
              LtrText(detail.employeeCode),
              Text(l10n.scheduledShift),
              LtrText(detail.shiftLabel),
              Text(l10n.recordedCheckIn),
              LtrText(detail.checkInHm),
              Text(l10n.recordedCheckOut),
              LtrText(detail.checkOutHm ?? l10n.missing),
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
              if (_error != null) Text(_error!),
            ],
          );
        },
      ),
      footer: FutureBuilder<ReviewDetail>(
        future: _future,
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const SizedBox.shrink();
          }
          if (snapshot.data!.kind == 'missing_schedule') {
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
                label: snapshot.data!.kind == 'late_manual'
                    ? l10n.saveLateDecision
                    : l10n.saveCorrection,
                onPressed: () => _save(snapshot.data!),
              ),
            ],
          );
        },
      ),
    );
  }
}
