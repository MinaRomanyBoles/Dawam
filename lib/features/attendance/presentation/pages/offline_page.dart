import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/connectivity_cubit.dart';
import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/l10n.dart';
import '../bloc/punch_bloc.dart';

class OfflinePage extends StatelessWidget {
  const OfflinePage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AuroraScaffold(
      body: SystemStateView(
        kind: SystemStateKind.offline,
        title: l10n.offlineTitle,
        body: '${l10n.offlineBody}\n\n${l10n.offlineNoCache}',
        actionLabel: l10n.reconnectRetry,
        onAction: () async {
          await context.read<ConnectivityCubit>().refresh();
          if (context.mounted && context.read<ConnectivityCubit>().state) {
            final punch = context.read<PunchBloc>().state;
            if (punch.phase == PunchPhase.receipt) {
              context.go('/punch/receipt');
            } else {
              context.go(punch.unresolved ? '/punch/unknown' : '/');
            }
          }
        },
      ),
    );
  }
}
