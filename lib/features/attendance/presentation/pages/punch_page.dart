import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/connectivity_cubit.dart';
import '../../../../core/design/aurora_tokens.dart';
import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/l10n.dart';
import '../../domain/punch_models.dart';
import '../bloc/punch_bloc.dart';

class PunchPage extends StatefulWidget {
  const PunchPage({
    super.key,
    this.initialAction = PunchAction.inn,
    this.externalBranchToken,
  });

  final PunchAction initialAction;
  final String? externalBranchToken;

  @override
  State<PunchPage> createState() => _PunchPageState();
}

class _PunchPageState extends State<PunchPage> {
  final _code = TextEditingController();
  final _pin = TextEditingController();
  int _lastBranchLinkNonce = 0;

  @override
  void initState() {
    super.initState();
    final bloc = context.read<PunchBloc>();
    _lastBranchLinkNonce = bloc.state.branchLinkNonce;
    final externalToken = widget.externalBranchToken?.trim();
    if (externalToken != null && externalToken.isNotEmpty) {
      _code.clear();
      _pin.clear();
      bloc.add(PunchBranchLinkSelected(externalToken));
      return;
    }
    final restart =
        !bloc.state.unresolved &&
        bloc.state.challenge == null &&
        (bloc.state.phase == PunchPhase.editing ||
            bloc.state.phase == PunchPhase.receipt ||
            bloc.state.phase == PunchPhase.error);
    if (restart) {
      bloc.add(
        PunchStarted(
          action: widget.initialAction,
          branchToken: bloc.state.branchToken,
        ),
      );
    }
  }

  @override
  void didUpdateWidget(covariant PunchPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextToken = widget.externalBranchToken?.trim();
    if (nextToken != null &&
        nextToken.isNotEmpty &&
        nextToken != oldWidget.externalBranchToken?.trim()) {
      _code.clear();
      _pin.clear();
      context.read<PunchBloc>().add(PunchBranchLinkSelected(nextToken));
    }
  }

  @override
  void dispose() {
    _code.dispose();
    _pin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return BlocConsumer<PunchBloc, PunchState>(
      listener: (context, state) {
        if (state.branchLinkNonce != _lastBranchLinkNonce) {
          _lastBranchLinkNonce = state.branchLinkNonce;
          _code.clear();
          _pin.clear();
        }
        if (state.employeeCode.isEmpty &&
            state.pin.isEmpty &&
            state.phase != PunchPhase.preparing &&
            state.phase != PunchPhase.verifying) {
          if (_code.text.isNotEmpty) {
            _code.clear();
          }
          if (_pin.text.isNotEmpty) {
            _pin.clear();
          }
        }
        if (state.message == 'offline') {
          context.go('/reconnect');
        } else if (state.phase == PunchPhase.needQr) {
          context.go('/punch/scan');
        } else if (state.phase == PunchPhase.needLocation) {
          context.go('/punch/location');
        } else if (state.phase == PunchPhase.verifying) {
          context.go('/punch/verifying');
        } else if (state.phase == PunchPhase.receipt) {
          context.go('/punch/receipt');
        } else if (state.phase == PunchPhase.outside) {
          context.go('/punch/outside');
        } else if (state.phase == PunchPhase.unknown) {
          context.go('/punch/unknown');
        }
      },
      builder: (context, state) {
        final isOut = state.action == PunchAction.out;
        return AuroraScaffold(
          header: AuroraHeader(
            title: isOut ? l10n.checkOut : l10n.recordAttendance,
            onBack: () {
              _code.clear();
              _pin.clear();
              context.read<PunchBloc>().add(PunchAttemptAbandoned());
              context.go('/');
            },
          ),
          body: ListView(
            children: [
              Semantics(
                label: l10n.attendanceType,
                child: Row(
                  children: [
                    Expanded(
                      child: _ActionChip(
                        label: l10n.checkIn,
                        selected: !isOut,
                        onTap: () => context.read<PunchBloc>().add(
                          PunchActionChanged(PunchAction.inn),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _ActionChip(
                        label: l10n.checkOut,
                        selected: isOut,
                        onTap: () => context.read<PunchBloc>().add(
                          PunchActionChanged(PunchAction.out),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              GlassCard(
                child: Column(
                  children: [
                    AuroraField(
                      label: l10n.employeeId,
                      controller: _code,
                      hint: '000001',
                      ltr: true,
                    ),
                    const SizedBox(height: 16),
                    AuroraField(
                      label: l10n.pinLabel,
                      controller: _pin,
                      obscure: true,
                      keyboardType: TextInputType.number,
                      ltr: true,
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        const Icon(Icons.my_location, size: 18),
                        const SizedBox(width: 8),
                        Expanded(child: Text(l10n.branchAuto)),
                      ],
                    ),
                    if (state.message != null) ...[
                      const SizedBox(height: 12),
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
                            : state.message == 'policy_changed'
                            ? l10n.policyChangedRetry
                            : state.message == 'location_config_invalid'
                            ? l10n.locationConfigInvalid
                            : state.message == 'offline'
                            ? l10n.offlineTitle
                            : (state.message == 'rate_limited' ||
                                      state.message == 'cooldown') &&
                                  state.retryAfterSeconds != null
                            ? l10n.retryAfterSeconds(state.retryAfterSeconds!)
                            : l10n.genericPunchError,
                        style: const TextStyle(color: AuroraTokens.error),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          footer: Column(
            children: [
              PrimaryButton(
                label: isOut ? l10n.confirmCheckOut : l10n.confirmCheckIn,
                busy: state.busy,
                onPressed: state.busy
                    ? null
                    : () {
                        if (!context.read<ConnectivityCubit>().state) {
                          context.go('/reconnect');
                          return;
                        }
                        context.read<PunchBloc>().add(
                          PunchSubmitted(
                            employeeCode: _code.text.trim(),
                            pin: _pin.text.trim(),
                          ),
                        );
                      },
              ),
              const SizedBox(height: 12),
              SecondaryButton(
                label: l10n.scanQr,
                icon: Icons.qr_code_scanner,
                onPressed: () => context.go('/punch/scan'),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () {
                  _code.clear();
                  _pin.clear();
                  context.read<PunchBloc>().add(PunchReset());
                  context.go('/');
                },
                child: Text(l10n.cancel),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ActionChip extends StatelessWidget {
  const _ActionChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: AuroraTokens.touchMin,
      child: FilledButton(
        onPressed: onTap,
        style: FilledButton.styleFrom(
          backgroundColor: selected
              ? AuroraTokens.primary
              : AuroraTokens.primaryContainer,
          foregroundColor: selected ? Colors.white : AuroraTokens.primary,
        ),
        child: Text(label),
      ),
    );
  }
}
