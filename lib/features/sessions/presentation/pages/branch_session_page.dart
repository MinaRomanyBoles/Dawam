import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/time/cairo_time.dart';
import '../../domain/branch_session_repository.dart';
import '../../domain/session_models.dart';
import '../bloc/branch_session_cubit.dart';

class BranchSessionPage extends StatefulWidget {
  const BranchSessionPage({
    super.key,
    required this.companyId,
    required this.branchId,
  });

  final String companyId;
  final String branchId;

  @override
  State<BranchSessionPage> createState() => _BranchSessionPageState();
}

class _BranchSessionPageState extends State<BranchSessionPage> {
  BranchSessionCubit? _cubit;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _cubit ??= BranchSessionCubit(
      repository: context.read<BranchSessionRepository>(),
      companyId: widget.companyId,
      branchId: widget.branchId,
    )..load();
  }

  @override
  void didUpdateWidget(covariant BranchSessionPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.companyId != widget.companyId ||
        oldWidget.branchId != widget.branchId) {
      _cubit?.close();
      _cubit = BranchSessionCubit(
        repository: context.read<BranchSessionRepository>(),
        companyId: widget.companyId,
        branchId: widget.branchId,
      )..load();
    }
  }

  @override
  void dispose() {
    _cubit?.close();
    super.dispose();
  }

  DateTime? _until(bool continuous) {
    if (continuous) {
      return null;
    }
    return _sessionEndUtc;
  }

  DateTime? _sessionEndUtc;

  Future<bool> _pickSessionEnd() async {
    final cairoNow = CairoTime.toCairo(DateTime.now().toUtc());
    final date = await showDatePicker(
      context: context,
      initialDate: DateTime(cairoNow.year, cairoNow.month, cairoNow.day),
      firstDate: DateTime(cairoNow.year, cairoNow.month, cairoNow.day),
      lastDate: DateTime(cairoNow.year + 1, cairoNow.month, cairoNow.day),
    );
    if (date == null || !mounted) {
      return false;
    }
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: cairoNow.hour, minute: cairoNow.minute),
    );
    if (time == null || !mounted) {
      return false;
    }
    final hm =
        '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
    try {
      final utc = CairoTime.utcFromLocal(localDate: date, hm: hm);
      if (!utc.isAfter(DateTime.now().toUtc())) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.sessionEndRequired)),
        );
        return false;
      }
      setState(() => _sessionEndUtc = utc);
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(context.l10n.sessionEnd),
          content: LtrText(
            '${CairoTime.formatDate(utc)} ${CairoTime.formatHm(utc)}',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(context.l10n.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(context.l10n.save),
            ),
          ],
        ),
      );
      return confirmed == true;
    } on CairoTimeException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.sessionEndRequired)),
        );
      }
      return false;
    }
  }

  Future<void> _control(
    BranchSessionSnapshot session,
    String action, {
    bool? continuous,
    bool? requiresQr,
    bool? requiresLocation,
  }) async {
    final timedStart = action == 'start' && !(continuous ?? session.continuous);
    if (timedStart) {
      final picked = await _pickSessionEnd();
      if (!picked) {
        return;
      }
    }
    if (!mounted) {
      return;
    }
    await _cubit!.control(
      action: action,
      continuous: continuous ?? session.continuous,
      requiresQr: requiresQr ?? session.requiresQr,
      requiresLocation: requiresLocation ?? session.requiresLocation,
      until: _until(continuous ?? session.continuous),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AuroraScaffold(
      header: AuroraHeader(
        title: l10n.branchSession,
        onBack: () => context.go('/manager/${widget.companyId}/more'),
      ),
      body: BlocBuilder<BranchSessionCubit, BranchSessionViewState>(
        bloc: _cubit,
        builder: (context, snapshot) {
          if (snapshot.loading && snapshot.snapshot == null) {
            return SystemStateView(
              kind: SystemStateKind.loading,
              title: l10n.loading,
              body: l10n.branchSession,
            );
          }
          if (snapshot.error != null || snapshot.snapshot == null) {
            return SystemStateView(
              kind: SystemStateKind.error,
              title: l10n.errorTitle,
              body: context.l10n.errorTitle,
            );
          }
          final session = snapshot.snapshot!;
          return ListView(
            children: [
              Text(
                session.branchName,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              if (session.startedAt != null)
                LtrText(CairoTime.formatHm(session.startedAt!)),
              StatusBadge(
                label: session.state == BranchSessionState.active
                    ? l10n.sessionActive
                    : session.state.name,
                color: Theme.of(context).colorScheme.primary,
                background: Theme.of(context).colorScheme.primaryContainer,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: session.continuous
                        ? PrimaryButton(
                            label: l10n.continuous,
                            onPressed: () => _control(
                              session,
                              session.state == BranchSessionState.inactive
                                  ? 'start'
                                  : 'start',
                              continuous: true,
                            ),
                          )
                        : SecondaryButton(
                            label: l10n.continuous,
                            onPressed: () =>
                                _control(session, 'start', continuous: true),
                          ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: session.continuous
                        ? SecondaryButton(
                            label: l10n.timed,
                            onPressed: () =>
                                _control(session, 'start', continuous: false),
                          )
                        : PrimaryButton(
                            label: l10n.timed,
                            onPressed: () =>
                                _control(session, 'start', continuous: false),
                          ),
                  ),
                ],
              ),
              SwitchListTile(
                title: Text(l10n.qrVerification),
                subtitle: Text(l10n.qrRequiredHint),
                value: session.requiresQr,
                onChanged: session.state == BranchSessionState.inactive
                    ? null
                    : (value) => _control(session, 'policy', requiresQr: value),
              ),
              SwitchListTile(
                title: Text(l10n.locationVerification),
                subtitle: Text(l10n.locationHint),
                value: session.requiresLocation,
                onChanged: session.state == BranchSessionState.inactive
                    ? null
                    : (value) =>
                          _control(session, 'policy', requiresLocation: value),
              ),
              Text(l10n.allowedRadiusFixed('${session.verificationRadiusM}')),
              Text(l10n.manualStopHint),
              Text(l10n.autoEndHint),
            ],
          );
        },
      ),
      footer: BlocBuilder<BranchSessionCubit, BranchSessionViewState>(
        bloc: _cubit,
        builder: (context, snapshot) {
          final session = snapshot.snapshot;
          final paused = session?.state == BranchSessionState.paused;
          final inactive =
              session == null ||
              session.state == BranchSessionState.inactive ||
              session.state == BranchSessionState.expired;
          return Column(
            children: [
              SecondaryButton(
                label: l10n.viewBranchQr,
                onPressed: () => context.go(
                  '/manager/${widget.companyId}/sessions/${widget.branchId}/qr',
                ),
              ),
              const SizedBox(height: 12),
              PrimaryButton(
                label: inactive
                    ? l10n.startSession
                    : paused
                    ? l10n.resumeSession
                    : l10n.pauseSession,
                onPressed: session == null
                    ? null
                    : () => _control(
                        session,
                        inactive
                            ? 'start'
                            : paused
                            ? 'resume'
                            : 'pause',
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}
