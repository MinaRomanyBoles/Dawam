import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../auth/domain/auth_repository.dart';
import '../../../auth/presentation/bloc/session_bloc.dart';
import '../../domain/preferences_repository.dart';
import '../bloc/preferences_bloc.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.companyId});
  final String companyId;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final prefs = context.watch<PreferencesBloc>().state;
    return AuroraScaffold(
      header: AuroraHeader(
        title: l10n.languageSettings,
        onBack: () => context.go('/manager/$companyId/more'),
      ),
      body: ListView(
        children: [
          Text(l10n.appLanguage),
          RadioGroup<LanguagePreference>(
            groupValue: prefs.preference,
            onChanged: (value) {
              if (value != null) {
                context.read<PreferencesBloc>().add(
                  PreferencesLanguageSelected(value),
                );
              }
            },
            child: Column(
              children: [
                RadioListTile<LanguagePreference>(
                  title: Text(l10n.switchToArabic),
                  value: LanguagePreference.arabic,
                ),
                RadioListTile<LanguagePreference>(
                  title: Text(l10n.switchToEnglish),
                  value: LanguagePreference.english,
                ),
                RadioListTile<LanguagePreference>(
                  title: Text(l10n.deviceLanguage),
                  value: LanguagePreference.device,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(l10n.managerSecurity),
          ListTile(
            title: Text(l10n.autoLock),
            subtitle: Text(l10n.requireUnlock),
          ),
          ListTile(
            title: Text(l10n.activeSession),
            trailing: Text(l10n.secured),
          ),
          ListTile(
            title: Text(l10n.linkGoogle),
            onTap: () async {
              context.read<SessionBloc>().expectCallback();
              await context.read<AuthRepository>().linkGoogle();
            },
          ),
          ListTile(
            title: Text(l10n.setAccountPassword),
            onTap: () async {
              final password = TextEditingController();
              final saved = await showDialog<bool>(
                context: context,
                builder: (context) {
                  return AlertDialog(
                    title: Text(l10n.setAccountPassword),
                    content: AuroraField(
                      label: l10n.password,
                      controller: password,
                      obscure: true,
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: Text(l10n.cancel),
                      ),
                      TextButton(
                        onPressed: () => Navigator.pop(context, true),
                        child: Text(l10n.save),
                      ),
                    ],
                  );
                },
              );
              if (saved == true &&
                  password.text.length >= 8 &&
                  context.mounted) {
                await context.read<AuthRepository>().updatePassword(
                  password.text,
                );
              }
              password.dispose();
            },
          ),
        ],
      ),
      footer: PrimaryButton(
        label: l10n.safeSignOut,
        onPressed: () {
          context.read<SessionBloc>().add(const SessionSignedOut());
          context.go('/');
        },
      ),
    );
  }
}
