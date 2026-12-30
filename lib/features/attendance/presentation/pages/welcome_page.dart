import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design/aurora_tokens.dart';
import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../settings/domain/preferences_repository.dart';
import '../../../settings/presentation/bloc/preferences_bloc.dart';
import '../bloc/punch_bloc.dart';

class WelcomePage extends StatelessWidget {
  const WelcomePage({super.key, this.invalidLink = false});

  final bool invalidLink;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    return AuroraScaffold(
      header: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AuroraTokens.primaryContainer,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.schedule, color: AuroraTokens.primary),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              l10n.appName,
              style: Theme.of(context).textTheme.titleMedium,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Flexible(
            child: LanguageToggle(
              label: isArabic ? l10n.switchToEnglish : l10n.switchToArabic,
              onPressed: () {
                context.read<PreferencesBloc>().add(
                  PreferencesLanguageSelected(
                    isArabic
                        ? LanguagePreference.english
                        : LanguagePreference.arabic,
                  ),
                );
              },
            ),
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final imageSize = (constraints.maxHeight * 0.28).clamp(72.0, 208.0);
          return SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (invalidLink)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        l10n.invalidBranchLink,
                        style: const TextStyle(color: AuroraTokens.error),
                      ),
                    ),
                  if (context.watch<PunchBloc>().state.recoveryRequestId !=
                      null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: SecondaryButton(
                        label: l10n.resumePreviousAttempt,
                        onPressed: () {
                          context.read<PunchBloc>().add(PunchResumeRecovery());
                          context.go('/punch/unknown');
                        },
                      ),
                    ),
                  Image.asset(
                    'assets/images/welcome_clock.png',
                    width: imageSize,
                    height: imageSize,
                    semanticLabel: l10n.welcomeTitle,
                  ),
                  const SizedBox(height: 24),
                  Text(
                    l10n.welcomeTitle,
                    style: Theme.of(context).textTheme.displayLarge,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    l10n.welcomeSubtitle,
                    style: Theme.of(context).textTheme.bodyLarge,
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          );
        },
      ),
      footer: Column(
        children: [
          PrimaryButton(
            label: l10n.recordAttendance,
            icon: Icons.task_alt,
            onPressed: () => context.go('/punch'),
          ),
          const SizedBox(height: 12),
          SecondaryButton(
            label: l10n.scanQr,
            icon: Icons.qr_code_scanner,
            onPressed: () => context.go('/punch/scan'),
          ),
          const SizedBox(height: 12),
          TextButton.icon(
            onPressed: () => context.go('/auth/sign-in'),
            icon: const Icon(Icons.admin_panel_settings),
            label: Text(l10n.managerSignIn),
          ),
        ],
      ),
    );
  }
}
