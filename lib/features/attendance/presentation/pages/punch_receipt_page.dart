import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/time/cairo_time.dart';
import '../../domain/punch_models.dart';
import '../bloc/punch_bloc.dart';

class PunchReceiptPage extends StatelessWidget {
  const PunchReceiptPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final receipt = context.watch<PunchBloc>().state.receipt;
    if (receipt == null) {
      return AuroraScaffold(
        body: SystemStateView(
          kind: SystemStateKind.error,
          title: l10n.errorTitle,
          body: l10n.genericPunchError,
          actionLabel: l10n.backToHome,
          onAction: () => context.go('/'),
        ),
      );
    }
    final isOut = receipt.action == PunchAction.out;
    return AuroraScaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            children: [
              const SizedBox(height: 24),
              ExcludeSemantics(
                child: Icon(
                  Icons.check_circle,
                  size: 72,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
              const SizedBox(height: 16),
              Semantics(
                header: true,
                liveRegion: true,
                child: Text(
                  isOut ? l10n.checkedOut : l10n.checkedIn,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineLarge,
                ),
              ),
              Text(
                isOut ? l10n.checkedOutBody : l10n.checkedInBody,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l10n.recordedTime),
                    LtrText(
                      CairoTime.formatHm(receipt.occurredAt),
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    Text(l10n.cairoTime),
                    const SizedBox(height: 12),
                    Text(l10n.branch),
                    Text(receipt.branchName ?? '—'),
                    const SizedBox(height: 12),
                    Text(l10n.employeeId),
                    LtrText(receipt.employeeCode),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Text(isOut ? l10n.sessionClears : l10n.waitFiveMinutes),
            ],
          ),
        ),
      ),
      footer: PrimaryButton(
        label: l10n.done,
        onPressed: () {
          context.read<PunchBloc>().add(PunchReset());
          context.go('/');
        },
      ),
    );
  }
}
