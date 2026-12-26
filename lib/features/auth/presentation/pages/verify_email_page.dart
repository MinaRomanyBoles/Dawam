import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/l10n.dart';
import '../../domain/auth_repository.dart';
import '../bloc/session_bloc.dart';

class VerifyEmailPage extends StatelessWidget {
  const VerifyEmailPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final email = context.watch<SessionBloc>().state.pendingEmail ?? '';
    return AuroraScaffold(
      header: AuroraHeader(
        title: l10n.verifyEmailTitle,
        onBack: () => context.go('/auth/register'),
      ),
      body: Column(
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
      footer: Column(
        children: [
          SecondaryButton(
            label: l10n.resendLink,
            onPressed: () =>
                context.read<AuthRepository>().resendVerification(email),
          ),
          const SizedBox(height: 12),
          PrimaryButton(
            label: l10n.iveVerified,
            onPressed: () async {
              context.read<SessionBloc>().add(const SessionStarted());
              final user = await context.read<AuthRepository>().currentUser();
              if (!context.mounted) return;
              if (user?.emailConfirmed == true) {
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
  }
}
