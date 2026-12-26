import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/network/app_failure.dart';
import '../../domain/schedule_models.dart';
import '../../domain/schedule_repository.dart';

class SchedulesPage extends StatefulWidget {
  const SchedulesPage({super.key, required this.companyId});
  final String companyId;

  @override
  State<SchedulesPage> createState() => _SchedulesPageState();
}

class _SchedulesPageState extends State<SchedulesPage> {
  late Future<ScheduleSummary> _future;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    _future = context.read<ScheduleRepository>().load(widget.companyId);
  }

  Future<void> _edit(ScheduleSummary schedule) async {
    final start = TextEditingController(text: schedule.startHm);
    final end = TextEditingController(text: schedule.endHm);
    var effective = DateTime.tryParse(schedule.effectiveOn) ?? DateTime.now();
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialog) {
            final l10n = context.l10n;
            return AlertDialog(
              title: Text(l10n.addOrEditShift),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AuroraField(
                    label: l10n.shiftStart,
                    controller: start,
                    ltr: true,
                  ),
                  const SizedBox(height: 12),
                  AuroraField(label: l10n.shiftEnd, controller: end, ltr: true),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l10n.effective),
                    subtitle: LtrText(
                      '${effective.year}-${effective.month.toString().padLeft(2, '0')}-${effective.day.toString().padLeft(2, '0')}',
                    ),
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: effective,
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2100),
                      );
                      if (picked != null) {
                        setDialog(() => effective = picked);
                      }
                    },
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: Text(l10n.cancel),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: Text(l10n.save),
                ),
              ],
            );
          },
        );
      },
    );
    if (saved != true || !mounted) {
      start.dispose();
      end.dispose();
      return;
    }
    try {
      await context.read<ScheduleRepository>().saveSchedule(
        companyId: widget.companyId,
        startHm: start.text.trim(),
        endHm: end.text.trim(),
        effectiveOn: effective,
      );
      setState(_reload);
    } on AppFailure catch (failure) {
      if (mounted) {
        final message = failure.code == 'period_closed'
            ? context.l10n.periodClosedEdit
            : failure.code == 'schedule_conflict'
            ? context.l10n.scheduleConflict
            : failure.message;
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(message)));
      }
    } finally {
      start.dispose();
      end.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AuroraScaffold(
      header: AuroraHeader(
        title: l10n.workSchedules,
        onBack: () => context.go('/manager/${widget.companyId}/more'),
      ),
      body: FutureBuilder<ScheduleSummary>(
        future: _future,
        builder: (context, snapshot) {
          if (!snapshot.hasData && !snapshot.hasError) {
            return SystemStateView(
              kind: SystemStateKind.loading,
              title: l10n.loading,
              body: l10n.workSchedules,
            );
          }
          if (snapshot.hasError) {
            return SystemStateView(
              kind: SystemStateKind.error,
              title: l10n.errorTitle,
              body: snapshot.error.toString(),
            );
          }
          final schedule = snapshot.data!;
          return ListView(
            children: [
              GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l10n.weeklySchedule(schedule.branchName)),
                    Text('${l10n.effective}: '),
                    LtrText(schedule.effectiveOn),
                    if (schedule.inherited) Text(l10n.inherited),
                    LtrText('${schedule.startHm} – ${schedule.endHm}'),
                    Text('${l10n.weeklyRest}: ${schedule.restWeekday}'),
                    Text(l10n.weekdays),
                    for (final day in schedule.days)
                      LtrText('${day.weekday}: ${day.startHm} – ${day.endHm}'),
                  ],
                ),
              ),
            ],
          );
        },
      ),
      footer: Column(
        children: [
          PrimaryButton(
            label: l10n.addOrEditShift,
            onPressed: () async {
              final schedule = await _future;
              if (mounted) {
                await _edit(schedule);
              }
            },
          ),
          TextButton(
            onPressed: () =>
                context.go('/manager/${widget.companyId}/exceptions'),
            child: Text(l10n.leaveMissions),
          ),
        ],
      ),
    );
  }
}
