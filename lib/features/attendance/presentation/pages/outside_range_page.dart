import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/l10n.dart';
import '../bloc/punch_bloc.dart';

class OutsideRangePage extends StatelessWidget {
  const OutsideRangePage({
    super.key,
    this.distanceM,
    this.allowedRadiusM,
    this.branchName,
  });

  final double? distanceM;
  final int? allowedRadiusM;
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
          final punchState = context.watch<PunchBloc>().state;
          final measured = distanceM ?? punchState.distanceM;
          final radius = allowedRadiusM ?? punchState.allowedRadiusM;
          final distanceLabel = measured == null
              ? l10n.distanceUnavailable
              : l10n.meters(measured.toStringAsFixed(2));
          final radiusLabel = radius == null
              ? l10n.allowedRadiusUnavailable
              : l10n.meters('$radius');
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
                      Semantics(
                        container: true,
                        label: l10n.currentDistance,
                        value: distanceLabel,
                        child: ExcludeSemantics(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(l10n.currentDistance),
                              LtrText(distanceLabel),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Semantics(
                        container: true,
                        label: l10n.allowedRange,
                        value: radiusLabel,
                        child: ExcludeSemantics(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(l10n.allowedRange),
                              LtrText(radiusLabel),
                            ],
                          ),
                        ),
                      ),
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
