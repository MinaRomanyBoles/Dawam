import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/l10n.dart';
import '../../domain/session_models.dart';
import '../bloc/session_bloc.dart';

class VerifyEmailPage extends StatelessWidget {
  const VerifyEmailPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return BlocBuilder<SessionBloc, SessionState>(
      builder: (context, state) {
        final email = state.pendingEmail ?? '';
        return AuroraScaffold(
          header: AuroraHeader(
            title: l10n.verifyEmailTitle,
            onBack: () => context.go('/auth/register'),
          ),
          body: SingleChildScrollView(
            child: Column(
              children: [
                const Icon(Icons.mark_email_unread_outlined, size: 64),
                const SizedBox(height: 16),
                Text(
                  l10n.checkYourEmail,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 8),
                Text(l10n.verifyEmailBody(email), textAlign: TextAlign.center),
                LtrText(email),
              ],
            ),
          ),
          footer: Column(
            children: [
              SecondaryButton(
                label: l10n.resendLink,
                onPressed: () =>
                    context.read<SessionBloc>().requestResendVerification(),
              ),
              const SizedBox(height: 12),
              PrimaryButton(
                label: l10n.iveVerified,
                busy: state.busy,
                onPressed: () async {
                  final bloc = context.read<SessionBloc>();
                  final pending = bloc.settleCommand();
                  bloc.requestUserRefresh();
                  final next = await pending;
                  if (!context.mounted) return;
                  if (next.status == AuthStatus.authenticated) {
                    context.go('/auth/company');
                  }
                },
              ),
              TextButton(
                onPressed: () => context.go('/auth/sign-in'),
                child: Text(l10n.backToSignIn),
              ),
            ],
          ),
        );
      },
    );
  }
}
