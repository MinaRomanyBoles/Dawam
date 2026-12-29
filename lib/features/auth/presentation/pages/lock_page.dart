import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design/aurora_tokens.dart';
import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/l10n.dart';
import '../bloc/session_bloc.dart';

class ManagerLockPage extends StatelessWidget {
  const ManagerLockPage({super.key, this.resumeInPlace = false, this.onReauth});

  /// When true, this lock screen is rendered as an opaque barrier over an
  /// active manager page (for example, while awaiting a system file dialog).
  /// Unlocking dismisses the barrier in place without destroying page state.
  final bool resumeInPlace;
  final VoidCallback? onReauth;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return BlocListener<SessionBloc, SessionState>(
      listener: (context, state) {
        if (state.status.name == 'authenticated' && !resumeInPlace) {
          context.go('/manager/companies');
        } else if (state.status.name == 'unauthenticated') {
          if (onReauth != null) {
            onReauth!();
          } else if (!resumeInPlace) {
            context.go('/auth/sign-in');
          }
        }
      },
      child: AuroraScaffold(
        header: Center(
          child: Text(
            l10n.appName,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        body: SingleChildScrollView(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.lock, size: 64, color: AuroraTokens.primary),
              const SizedBox(height: 16),
              Text(
                l10n.lockTitle,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineLarge,
              ),
              const SizedBox(height: 8),
              Text(l10n.lockBody, textAlign: TextAlign.center),
            ],
          ),
        ),
        footer: Column(
          children: [
            PrimaryButton(
              label: l10n.unlockWithDevice,
              icon: Icons.fingerprint,
              onPressed: () => context.read<SessionBloc>().add(
                const SessionUnlockRequested(),
              ),
            ),
            const SizedBox(height: 12),
            SecondaryButton(
              label: l10n.signInAgain,
              icon: Icons.login,
              onPressed: () {
                context.read<SessionBloc>().add(const SessionReauthRequested());
                if (onReauth != null) {
                  onReauth!();
                } else if (!resumeInPlace) {
                  context.go('/auth/sign-in');
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}
