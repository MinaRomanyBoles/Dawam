import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/l10n.dart';
import '../bloc/punch_bloc.dart';

class VerifyingPage extends StatelessWidget {
  const VerifyingPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return BlocListener<PunchBloc, PunchState>(
      listener: (context, state) {
        if (state.phase == PunchPhase.receipt) {
          context.go('/punch/receipt');
        } else if (state.phase == PunchPhase.outside) {
          context.go('/punch/outside');
        } else if (state.phase == PunchPhase.unknown) {
          context.go('/punch/unknown');
        } else if (state.phase == PunchPhase.error) {
          context.go('/punch');
        }
      },
      child: AuroraScaffold(
        body: SystemStateView(
          kind: SystemStateKind.loading,
          title: l10n.verifyingTitle,
          body: '${l10n.verifyingBody}\n\n${l10n.keepScreenOpen}',
        ),
        footer: TextButton(
          onPressed: () {
            context.read<PunchBloc>().add(PunchMarkUnknown());
            context.go('/punch/unknown');
          },
          child: Text(l10n.couldNotConfirm),
        ),
      ),
    );
  }
}
