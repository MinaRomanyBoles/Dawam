import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design/aurora_tokens.dart';
import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/l10n.dart';
import '../../domain/punch_models.dart';
import '../bloc/punch_bloc.dart';

class VerifyLocationPage extends StatefulWidget {
  const VerifyLocationPage({super.key});

  @override
  State<VerifyLocationPage> createState() => _VerifyLocationPageState();
}

class _VerifyLocationPageState extends State<VerifyLocationPage> {
  @override
  void initState() {
    super.initState();
    context.read<PunchBloc>().add(PunchLocationConfirmed());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return BlocConsumer<PunchBloc, PunchState>(
      listener: (context, state) {
        if (state.phase == PunchPhase.verifying) {
          context.go('/punch/verifying');
        } else if (state.phase == PunchPhase.receipt) {
          context.go('/punch/receipt');
        } else if (state.phase == PunchPhase.outside) {
          context.go('/punch/outside');
        } else if (state.phase == PunchPhase.unknown) {
          context.go('/punch/unknown');
        } else if (state.phase == PunchPhase.error) {
          context.go('/punch');
        }
      },
      builder: (context, state) {
        final reading = state.location;
        return AuroraScaffold(
          header: AuroraHeader(
            title: l10n.verifyLocation,
            onBack: () {
              context.read<PunchBloc>().add(PunchAttemptAbandoned());
              context.go('/punch');
            },
          ),
          body: ListView(
            children: [
              GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l10n.branchZone(l10n.branch)),
                    const SizedBox(height: 8),
                    StatusBadge(
                      label: state.busy ? l10n.loading : l10n.ready,
                      color: AuroraTokens.onSuccess,
                      background: AuroraTokens.successContainer,
                    ),
                    const SizedBox(height: 16),
                    Text(l10n.allowedRadius),
                    LtrText(
                      state.allowedRadiusM == null
                          ? l10n.allowedRadiusUnavailable
                          : l10n.meters('${state.allowedRadiusM}'),
                    ),
                    const SizedBox(height: 12),
                    Text(l10n.coordinates),
                    LtrText(
                      reading == null
                          ? '—'
                          : '${reading.lat.toStringAsFixed(4)}, ${reading.lng.toStringAsFixed(4)} (±${reading.accuracyM.toStringAsFixed(0)}m)',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Text(
                l10n.whyLocation,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Text(l10n.whyLocationBody),
              if (state.message != null)
                Text(
                  state.message == 'location_denied'
                      ? l10n.locationDenied
                      : state.message == 'location_disabled'
                      ? l10n.locationDisabled
                      : state.message == 'location_stale'
                      ? l10n.locationStale
                      : state.message == 'location_weak'
                      ? l10n.gpsWeak
                      : state.message == 'gps_failed'
                      ? l10n.gpsFailed
                      : l10n.genericPunchError,
                ),
            ],
          ),
          footer: PrimaryButton(
            label: state.action == PunchAction.out
                ? l10n.completeCheckOut
                : l10n.completeCheckIn,
            busy: state.busy,
            onPressed: state.busy
                ? null
                : () => context.read<PunchBloc>().add(PunchLocationConfirmed()),
          ),
        );
      },
    );
  }
}
