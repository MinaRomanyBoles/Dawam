import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/company_flow_coordinator.dart';
import '../../../../app/os_sheet_guard.dart';
import '../../../../core/design/aurora_tokens.dart';
import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/failure_l10n.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../auth/presentation/bloc/session_bloc.dart';
import '../../domain/report_models.dart';
import '../../domain/report_repository.dart';
import '../bloc/reports_cubit.dart';

class ReportResultsPage extends StatefulWidget {
  const ReportResultsPage({
    super.key,
    required this.companyId,
    this.runId,
    this.kind = 'summary',
    this.branchId,
    this.departmentId,
    this.employeeId,
    this.from,
    this.to,
    this.status,
  });
  final String companyId;
  final String? runId;
  final String kind;
  final String? branchId;
  final String? departmentId;
  final String? employeeId;
  final String? from;
  final String? to;
  final String? status;

  @override
  State<ReportResultsPage> createState() => _ReportResultsPageState();
}

class _ReportResultsPageState extends State<ReportResultsPage> {
  ReportRun? _run;
  Object? _error;
  bool _exporting = false;
  String? _exportMessage;
  bool _exportFailed = false;
  ReportsCubit? _cubit;

  ReportFilters get _filters => ReportFilters(
    kind: widget.kind,
    branchId: widget.branchId,
    departmentId: widget.departmentId,
    employeeId: widget.employeeId,
    from: widget.from,
    to: widget.to,
    status: widget.status,
    runId: widget.runId,
  );

  ReportFilters _exportFiltersFor(ReportRun run) {
    final stored = run.filters;
    return ReportFilters(
      kind: widget.kind,
      branchId: stored['branch_id']?.toString() ?? widget.branchId,
      departmentId: stored['department_id']?.toString() ?? widget.departmentId,
      employeeId: stored['employee_id']?.toString() ?? widget.employeeId,
      from: stored['from']?.toString() ?? widget.from,
      to: stored['to']?.toString() ?? widget.to,
      status: stored['status']?.toString() ?? widget.status,
      runId: run.id,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_cubit != null) {
      return;
    }
    _cubit = ReportsCubit(
      repository: context.read<ReportRepository>(),
      coordinator: context.read<CompanyFlowCoordinator>(),
      companyId: widget.companyId,
    );
    _load();
  }

  @override
  void dispose() {
    _cubit?.close();
    super.dispose();
  }

  Future<void> _load() async {
    final coordinator = context.read<CompanyFlowCoordinator>();
    final started = coordinator.generation;
    try {
      final cubit = _cubit;
      if (cubit == null) {
        return;
      }
      final run = widget.runId == null
          ? await cubit.loadLast(_filters)
          : await cubit.readRun(widget.runId!, _filters);
      if (!mounted ||
          coordinator.acceptIfCurrent(
                companyId: widget.companyId,
                startedGeneration: started,
                value: true,
              ) ==
              null) {
        return;
      }
      if (cubit.state.error != null) {
        setState(() => _error = cubit.state.error);
        return;
      }
      setState(() => _run = run);
    } catch (error) {
      if (!mounted) return;
      if (coordinator.acceptIfCurrent(
            companyId: widget.companyId,
            startedGeneration: started,
            value: true,
          ) ==
          null) {
        return;
      }
      setState(() => _error = error);
    }
  }

  Future<void> _export() async {
    if (_exporting) return;
    final run = _run;
    if (run == null) return;
    final coordinator = context.read<CompanyFlowCoordinator>();
    final sessionBloc = context.read<SessionBloc>();
    final started = coordinator.generation;

    // Clear any prior export status immediately so a failed or cancelled export
    // never leaves a stale success banner on screen.
    setState(() {
      _exporting = true;
      _exportMessage = null;
      _exportFailed = false;
    });

    try {
      final csv = await _cubit!.exportCsv(run.id, _exportFiltersFor(run));
      if (!mounted ||
          coordinator.acceptIfCurrent(
                companyId: widget.companyId,
                startedGeneration: started,
                value: csv,
              ) ==
              null) {
        return;
      }
      final outcome = await OsSheetGuard.runWithSession(
        sessionBloc,
        () => FilePicker.platform.saveFile(
          fileName: 'dawam-report.csv',
          bytes: Uint8List.fromList(utf8.encode(csv)),
        ),
      );
      if (!mounted ||
          coordinator.acceptIfCurrent(
                companyId: widget.companyId,
                startedGeneration: started,
                value: true,
              ) ==
              null) {
        return;
      }
      if (!outcome.completed) {
        return;
      }
      final path = outcome.value;
      setState(() {
        _exportFailed = false;
        _exportMessage = path == null
            ? context.l10n.csvCancelled
            : context.l10n.csvSaved;
      });
    } catch (_) {
      if (!mounted) return;
      if (coordinator.acceptIfCurrent(
            companyId: widget.companyId,
            startedGeneration: started,
            value: true,
          ) ==
          null) {
        return;
      }
      setState(() {
        _exportFailed = true;
        _exportMessage = context.l10n.csvExportFailed;
      });
    } finally {
      if (mounted) {
        setState(() => _exporting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AuroraScaffold(
      header: AuroraHeader(
        title: l10n.reportResults,
        onBack: () => context.go('/manager/${widget.companyId}/reports'),
      ),
      body: _error != null
          ? SystemStateView(
              kind: SystemStateKind.error,
              title: l10n.errorTitle,
              body: localizeFailure(context, _error),
            )
          : _run == null
          ? SystemStateView(
              kind: SystemStateKind.empty,
              title: l10n.noSavedResult,
              body: l10n.emptyReportBody,
              actionLabel: l10n.refreshReport,
              onAction: () =>
                  context.go('/manager/${widget.companyId}/reports'),
            )
          : ListView(
              children: [
                for (final row in _run!.rows)
                  GlassCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(row.employeeName),
                        LtrText(row.employeeCode),
                        if (row.action != null) ...[
                          Text(
                            '${l10n.movements}: ${row.action == 'IN'
                                ? l10n.checkIn
                                : row.action == 'OUT'
                                ? l10n.checkOut
                                : row.action}',
                          ),
                          LtrText(row.recorded),
                          if (row.workday != null) LtrText(row.workday!),
                        ] else ...[
                          if (row.workday != null) LtrText(row.workday!),
                          Text(_statusLabel(context, row.status)),
                          if (row.partial.isNotEmpty) Text(l10n.partialState),
                          Text('${l10n.actual}: ${row.recorded}'),
                          if (row.inside.isNotEmpty)
                            Text('${l10n.insideShift}: ${row.inside}'),
                          if (row.early.isNotEmpty)
                            Text('${l10n.earlyExit}: ${row.early}'),
                          Text('${l10n.delay}: ${row.late}'),
                          Text('${l10n.gaps}: ${row.gaps}'),
                          Text('${l10n.shortfall}: ${row.shortfall}'),
                          Text('${l10n.overtimeBefore}: ${row.overtimeBefore}'),
                          Text('${l10n.overtimeAfter}: ${row.overtimeAfter}'),
                          Text('${l10n.offDayHours}: ${row.offDay}'),
                        ],
                      ],
                    ),
                  ),
                if (_exportMessage != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      _exportMessage!,
                      style: _exportFailed
                          ? const TextStyle(color: AuroraTokens.error)
                          : null,
                    ),
                  ),
              ],
            ),
      footer: PrimaryButton(
        label: l10n.saveCsv,
        busy: _exporting,
        onPressed: _run == null || _exporting ? null : _export,
      ),
    );
  }

  String _statusLabel(BuildContext context, String? status) {
    final l10n = context.l10n;
    return switch (status) {
      null || '' => l10n.notApplicable,
      'present' => l10n.present,
      'absent' => l10n.absent,
      'partial' => l10n.partialState,
      'leave' => l10n.personalLeave,
      'mission' => l10n.mission,
      'rest' => l10n.rest,
      'holiday' => l10n.publicHoliday,
      'pending' || 'pending_review' => l10n.pendingReview,
      _ => status,
    };
  }
}
