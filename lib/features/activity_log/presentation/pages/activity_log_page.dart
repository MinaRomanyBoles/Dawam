import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/design/manager_nav.dart';
import '../../../../core/l10n/l10n.dart';
import '../../domain/audit_event.dart';
import '../../domain/audit_filters.dart';
import '../../domain/audit_repository.dart';
import '../bloc/activity_log_cubit.dart';

class ActivityLogPage extends StatefulWidget {
  const ActivityLogPage({super.key, required this.companyId});

  final String companyId;

  @override
  State<ActivityLogPage> createState() => _ActivityLogPageState();
}

class _ActivityLogPageState extends State<ActivityLogPage> {
  ActivityLogCubit? _cubit;
  final _search = TextEditingController();
  final _actor = TextEditingController();
  final _entityKey = TextEditingController();
  DateTimeRange? _range;
  String? _entityType;
  String? _action;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _cubit ??= ActivityLogCubit(
      repository: context.read<AuditRepository>(),
      companyId: widget.companyId,
    )..load();
  }

  @override
  void dispose() {
    _search.dispose();
    _actor.dispose();
    _entityKey.dispose();
    _cubit?.close();
    super.dispose();
  }

  bool _isUuid(String value) {
    final parts = value.split('-');
    if (parts.length != 5) return false;
    const lengths = [8, 4, 4, 4, 12];
    for (var i = 0; i < parts.length; i++) {
      if (parts[i].length != lengths[i] ||
          !RegExp(r'^[0-9a-fA-F]+$').hasMatch(parts[i])) {
        return false;
      }
    }
    return true;
  }

  AuditFilters get _filters => AuditFilters(
    search: _search.text,
    actorId: _actor.text.trim(),
    entityKey: _entityKey.text,
    entityType: _entityType,
    action: _action,
    from: _range?.start,
    to: _range == null
        ? null
        : DateTime(
            _range!.end.year,
            _range!.end.month,
            _range!.end.day,
          ).add(const Duration(days: 1)),
  );

  Future<void> _apply() async {
    final actorId = _actor.text.trim();
    if (actorId.isNotEmpty && !_isUuid(actorId)) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.l10n.invalidActorId)));
      return;
    }
    await _cubit!.setFilters(_filters);
  }

  Future<void> _chooseRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 1),
      initialDateRange: _range,
    );
    if (!mounted || picked == null) return;
    setState(() => _range = picked);
    await _apply();
  }

  void _clear() {
    _search.clear();
    _actor.clear();
    _entityKey.clear();
    setState(() {
      _range = null;
      _entityType = null;
      _action = null;
    });
    _cubit?.clearFilters();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AuroraScaffold(
      header: AuroraHeader(
        title: l10n.activityLog,
        onBack: () => context.go('/manager/${widget.companyId}/more'),
      ),
      bottomNavigationBar: ManagerNavBar(companyId: widget.companyId, index: 3),
      body: _cubit == null
          ? const Center(child: CircularProgressIndicator())
          : BlocBuilder<ActivityLogCubit, ActivityLogState>(
              bloc: _cubit,
              builder: (context, state) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: _search,
                      textInputAction: TextInputAction.search,
                      onSubmitted: (_) => _apply(),
                      decoration: InputDecoration(
                        labelText: l10n.searchActivity,
                        prefixIcon: const Icon(Icons.search),
                        suffixIcon: IconButton(
                          tooltip: l10n.searchActivity,
                          onPressed: _apply,
                          icon: const Icon(Icons.search),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: _chooseRange,
                          icon: const Icon(Icons.date_range),
                          label: Text(
                            _range == null
                                ? l10n.dateRange
                                : '${MaterialLocalizations.of(context).formatMediumDate(_range!.start)} – ${MaterialLocalizations.of(context).formatMediumDate(_range!.end)}',
                          ),
                        ),
                        OutlinedButton(
                          onPressed: _clear,
                          child: Text(l10n.clearFilters),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _actor,
                      textInputAction: TextInputAction.search,
                      onSubmitted: (_) => _apply(),
                      decoration: InputDecoration(
                        labelText: l10n.actorFilter,
                        hintText: l10n.actorIdHint,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _entityKey,
                      textInputAction: TextInputAction.search,
                      onSubmitted: (_) => _apply(),
                      decoration: InputDecoration(
                        labelText: l10n.affectedRecordFilter,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String?>(
                            initialValue: _entityType,
                            isExpanded: true,
                            decoration: InputDecoration(
                              labelText: l10n.entityTypeFilter,
                            ),
                            items: [
                              DropdownMenuItem<String?>(
                                value: null,
                                child: Text(l10n.allEntities),
                              ),
                              for (final value in _entityTypes)
                                DropdownMenuItem<String?>(
                                  value: value,
                                  child: Text(_entityLabel(value, l10n)),
                                ),
                            ],
                            onChanged: (value) {
                              setState(() => _entityType = value);
                              _apply();
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: DropdownButtonFormField<String?>(
                            initialValue: _action,
                            isExpanded: true,
                            decoration: InputDecoration(
                              labelText: l10n.actionFilter,
                            ),
                            items: [
                              DropdownMenuItem<String?>(
                                value: null,
                                child: Text(l10n.allActions),
                              ),
                              for (final value in _actions)
                                DropdownMenuItem<String?>(
                                  value: value,
                                  child: Text(_actionLabel(value, l10n)),
                                ),
                            ],
                            onChanged: (value) {
                              setState(() => _action = value);
                              _apply();
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Expanded(child: _results(state, l10n)),
                  ],
                );
              },
            ),
    );
  }

  Widget _results(ActivityLogState state, dynamic l10n) {
    if (state.loading) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 12),
            Text(l10n.loading),
          ],
        ),
      );
    }
    if (state.error != null && state.events.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l10n.activityLogError),
            TextButton(onPressed: _cubit!.load, child: Text(l10n.retry)),
          ],
        ),
      );
    }
    if (state.events.isEmpty) {
      return Center(
        child: Text(
          state.filters.isEmpty ? l10n.noActivity : l10n.noMatchingActivity,
          textAlign: TextAlign.center,
        ),
      );
    }

    return ListView(
      children: [
        for (final event in state.events) _eventCard(event, l10n),
        if (state.error != null)
          TextButton(onPressed: _cubit!.loadMore, child: Text(l10n.retry)),
        if (state.hasMore)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: OutlinedButton(
              onPressed: state.loadingMore ? null : _cubit!.loadMore,
              child: state.loadingMore
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(l10n.loadMore),
            ),
          ),
      ],
    );
  }

  Widget _eventCard(AuditEvent event, dynamic l10n) {
    final localTime = event.eventTime.toLocal();
    final material = MaterialLocalizations.of(context);
    final time = TimeOfDay.fromDateTime(localTime).format(context);
    final date = '${material.formatMediumDate(localTime)} $time';
    final fullDate = '${material.formatFullDate(localTime)} $time';
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassCard(
        child: Material(
          color: Colors.transparent,
          child: ExpansionTile(
            tilePadding: EdgeInsets.zero,
            childrenPadding: const EdgeInsets.only(top: 8),
            title: Text(
              '${_actionLabel(event.action, l10n)} · ${_entityLabel(event.entityType, l10n)}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            subtitle: Text('${l10n.performedBy}: ${event.actorName}\n$date'),
            children: [
              _detailLine(l10n.affectedRecord, event.entityKey, ltr: true),
              _detailLine(l10n.actorId, event.actorId ?? '—', ltr: true),
              _detailLine(l10n.fullTimestamp, fullDate, ltr: true),
              if (event.reason?.trim().isNotEmpty == true)
                _detailLine(l10n.reason, event.reason!),
              ..._changes(event, l10n),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _changes(AuditEvent event, dynamic l10n) {
    final keys = {...event.oldValues.keys, ...event.newValues.keys}.toList()
      ..sort();
    final changed = keys.where(
      (key) =>
          jsonEncode(event.oldValues[key]) != jsonEncode(event.newValues[key]),
    );
    final widgets = <Widget>[];
    for (final key in changed) {
      widgets.add(
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _fieldLabel(key, l10n),
                style: Theme.of(context).textTheme.titleSmall,
              ),
              Text('${l10n.previousValue}: ${_display(event.oldValues[key])}'),
              Text('${l10n.newValue}: ${_display(event.newValues[key])}'),
            ],
          ),
        ),
      );
    }
    if (widgets.isEmpty) {
      widgets.add(
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(l10n.noChangesRecorded),
        ),
      );
    }
    return widgets;
  }

  Widget _detailLine(String label, String value, {bool ltr = false}) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(label)),
          const SizedBox(width: 8),
          Expanded(
            child: ltr
                ? LtrText(value, textAlign: TextAlign.end)
                : Text(value, textAlign: TextAlign.end),
          ),
        ],
      ),
    );
  }

  String _display(Object? value) {
    if (value == null) return '—';
    if (value is Map) {
      return value.entries
          .map(
            (entry) =>
                '${_humanize(entry.key.toString())}: ${_display(entry.value)}',
          )
          .join(', ');
    }
    if (value is List) return value.map(_display).join(', ');
    return value.toString();
  }

  String _humanize(String value) => value
      .replaceAll('_', ' ')
      .split(' ')
      .where((part) => part.isNotEmpty)
      .map((part) => '${part[0].toUpperCase()}${part.substring(1)}')
      .join(' ');

  String _fieldLabel(String value, dynamic l10n) => switch (value) {
    'name' => l10n.fieldName,
    'employee_code' => l10n.fieldEmployeeCode,
    'employee_id' => l10n.fieldEmployeeId,
    'branch_id' => l10n.fieldBranch,
    'department_id' => l10n.fieldDepartment,
    'archived_at' => l10n.fieldArchived,
    'active_dates' => l10n.fieldActiveDates,
    'entry_reason' => l10n.fieldEntryReason,
    'state' => l10n.fieldState,
    'stopped_at' => l10n.fieldStoppedAt,
    'requires_qr' => l10n.fieldRequiresQr,
    'requires_location' => l10n.fieldRequiresLocation,
    'verification_radius_m' => l10n.fieldVerificationRadius,
    'revision' => l10n.fieldRevision,
    'action' => l10n.fieldAction,
    'occurred_at' => l10n.fieldOccurredAt,
    'voided' => l10n.fieldVoided,
    'credential_version' => l10n.fieldCredentialVersion,
    _ => _humanize(value),
  };

  static const _entityTypes = [
    'company',
    'branch',
    'department',
    'employee',
    'assignment',
    'transfer',
    'schedule',
    'exception',
    'punch',
    'review',
    'period',
    'session',
    'session_policy',
    'branch_token',
  ];

  static const _actions = [
    'create',
    'update',
    'delete',
    'terminate',
    'reset_pin',
    'schedule',
    'save',
    'rotate',
    'issue',
    'amend',
    'manual',
    'resolve',
    'close',
    'reopen',
  ];

  String _entityLabel(String value, dynamic l10n) => switch (value) {
    'company' => l10n.companyEntity,
    'branch' => l10n.branchEntity,
    'department' => l10n.departmentEntity,
    'employee' => l10n.employeeEntity,
    'assignment' => l10n.assignmentEntity,
    'transfer' => l10n.transferEntity,
    'schedule' => l10n.scheduleEntity,
    'exception' => l10n.exceptionEntity,
    'punch' => l10n.punchEntity,
    'review' => l10n.reviewEntity,
    'period' => l10n.periodEntity,
    'session' => l10n.sessionEntity,
    'session_policy' => l10n.sessionPolicyEntity,
    'branch_token' => l10n.branchTokenEntity,
    _ => _humanize(value),
  };

  String _actionLabel(String value, dynamic l10n) => switch (value) {
    'create' => l10n.createAction,
    'update' => l10n.updateAction,
    'delete' => l10n.deleteAction,
    'terminate' => l10n.terminateAction,
    'reset_pin' => l10n.resetPinAction,
    'schedule' => l10n.scheduleAction,
    'save' => l10n.saveAction,
    'rotate' => l10n.rotateAction,
    'issue' => l10n.issueAction,
    'amend' => l10n.amendAction,
    'manual' => l10n.manualAction,
    'resolve' => l10n.resolveAction,
    'close' => l10n.closeAction,
    'reopen' => l10n.reopenAction,
    _ => _humanize(value),
  };
}
