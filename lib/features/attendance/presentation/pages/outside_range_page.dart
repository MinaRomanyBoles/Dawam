import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/l10n.dart';
import '../bloc/punch_bloc.dart';

class OutsideRangePage extends StatelessWidget {
  const OutsideRangePage({super.key, this.distanceM, this.branchName});

  final double? distanceM;
  final String? branchName;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return BlocListener<PunchBloc, PunchState>(
      listener: (context, state) {
        if (state.phase == PunchPhase.needLocation) {
          context.go('/punch/location');
        } else if (state.phase == PunchPhase.needQr) {
          context.go('/punch/scan');
        } else if (state.phase == PunchPhase.verifying) {
          context.go('/punch/verifying');
        } else if (state.phase == PunchPhase.receipt) {
          context.go('/punch/receipt');
        } else if (state.phase == PunchPhase.unknown) {
          context.go('/punch/unknown');
        } else if (state.phase == PunchPhase.error) {
          context.go('/punch');
        }
      },
      child: Builder(
        builder: (context) {
          final measured =
              distanceM ?? context.watch<PunchBloc>().state.distanceM;
          final distanceLabel = measured == null
              ? l10n.distanceUnavailable
              : l10n.meters(measured.toStringAsFixed(2));
          return AuroraScaffold(
            header: AuroraHeader(
              title: l10n.outsideTitle,
              onBack: () {
                context.read<PunchBloc>().add(PunchAttemptAbandoned());
                context.go('/');
              },
            ),
            body: ListView(
              children: [
                SystemStateView(
                  kind: SystemStateKind.error,
                  title: l10n.outsideHeading,
                  body: l10n.outsideBody(branchName ?? l10n.branch),
                ),
                GlassCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l10n.currentDistance),
                      LtrText(distanceLabel),
                      const SizedBox(height: 8),
                      Text(l10n.allowedRange),
                      LtrText(l10n.meters('50')),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Text(l10n.ifPermissionDenied),
                Text(l10n.enableLocationRetry),
              ],
            ),
            footer: Column(
              children: [
                PrimaryButton(
                  label: l10n.retryLocation,
                  onPressed: () {
                    context.read<PunchBloc>().add(PunchRetryAfterRejection());
                  },
                ),
                TextButton(
                  onPressed: () {
                    context.read<PunchBloc>().add(PunchReset());
                    context.go('/');
                  },
                  child: Text(l10n.cancel),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
