import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/l10n.dart';
import '../bloc/punch_bloc.dart';

class UnknownOutcomePage extends StatefulWidget {
  const UnknownOutcomePage({super.key});

  @override
  State<UnknownOutcomePage> createState() => _UnknownOutcomePageState();
}

class _UnknownOutcomePageState extends State<UnknownOutcomePage> {
  final _code = TextEditingController();
  final _pin = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    _pin.dispose();
    super.dispose();
  }

  Future<void> _confirmExit() async {
    final l10n = context.l10n;
    final leave = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.unknownExitTitle),
        content: Text(l10n.unknownExitBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.unknownExitConfirm),
          ),
        ],
      ),
    );
    if (leave == true && mounted) {
      _code.clear();
      _pin.clear();
      context.read<PunchBloc>().add(PunchUnknownParked());
      context.go('/');
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return BlocListener<PunchBloc, PunchState>(
      listener: (context, state) {
        if (state.phase == PunchPhase.receipt) {
          _code.clear();
          _pin.clear();
          context.go('/punch/receipt');
        }
      },
      child: AuroraScaffold(
        header: AuroraHeader(
          title: l10n.submissionStatus,
          onBack: _confirmExit,
        ),
        body: ListView(
          children: [
            SystemStateView(
              kind: SystemStateKind.unknown,
              title: l10n.unknownTitle,
              body: l10n.unknownBody,
            ),
            GlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.noDuplicatePin),
                  const SizedBox(height: 8),
                  Text(
                    context.watch<PunchBloc>().state.message == 'manager_review'
                        ? l10n.unknownManagerReview
                        : l10n.unknownHint,
                  ),
                  const SizedBox(height: 16),
                  AuroraField(
                    label: l10n.employeeId,
                    controller: _code,
                    hint: '000001',
                    ltr: true,
                  ),
                  const SizedBox(height: 12),
                  AuroraField(
                    label: l10n.pinLabel,
                    controller: _pin,
                    obscure: true,
                    keyboardType: TextInputType.number,
                    ltr: true,
                  ),
                ],
              ),
            ),
          ],
        ),
        footer: Column(
          children: [
            PrimaryButton(
              label: l10n.checkPreviousAttempt,
              busy: context.watch<PunchBloc>().state.busy,
              onPressed:
                  context.watch<PunchBloc>().state.busy ||
                      context.watch<PunchBloc>().state.message ==
                          'manager_review'
                  ? null
                  : () => context.read<PunchBloc>().add(
                      PunchRecoverRequested(
                        employeeCode: _code.text.trim(),
                        pin: _pin.text.trim(),
                      ),
                    ),
            ),
            TextButton(onPressed: _confirmExit, child: Text(l10n.backToHome)),
          ],
        ),
      ),
    );
  }
}
