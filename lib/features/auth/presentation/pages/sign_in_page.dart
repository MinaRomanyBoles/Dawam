import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/l10n.dart';
import '../../domain/session_models.dart';
import '../bloc/session_bloc.dart';

class ManagerSignInPage extends StatefulWidget {
  const ManagerSignInPage({super.key});

  @override
  State<ManagerSignInPage> createState() => _ManagerSignInPageState();
}

class _ManagerSignInPageState extends State<ManagerSignInPage> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _obscure = true;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final bloc = context.read<SessionBloc>();
    final pending = bloc.settleCommand();
    bloc.requestSignIn(email: _email.text.trim(), password: _password.text);
    final next = await pending;
    if (!mounted) return;
    if (next.errorMessage == null &&
        (next.status == AuthStatus.authenticated ||
            next.status == AuthStatus.awaitingVerification)) {
      context.go(
        next.status == AuthStatus.awaitingVerification
            ? '/auth/verify'
            : '/manager/companies',
      );
    }
  }

  String? _errorText(SessionState state) {
    if (state.errorMessage == 'config_missing') {
      return context.l10n.configMissing;
    }
    if (state.errorMessage == 'auth_failed') {
      return context.l10n.genericAuthError;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return BlocBuilder<SessionBloc, SessionState>(
      builder: (context, state) {
        final error = _errorText(state);
        return AuroraScaffold(
          header: AuroraHeader(
            title: l10n.signInTitle,
            onBack: () => context.go('/'),
          ),
          body: ListView(
            children: [
              Text(l10n.signInSubtitle),
              const SizedBox(height: 16),
              AuroraField(
                label: l10n.email,
                controller: _email,
                hint: 'name@example.com',
                keyboardType: TextInputType.emailAddress,
                ltr: true,
              ),
              const SizedBox(height: 16),
              AuroraField(
                label: l10n.password,
                controller: _password,
                obscure: _obscure,
                suffix: IconButton(
                  tooltip: l10n.showPassword,
                  onPressed: () => setState(() => _obscure = !_obscure),
                  icon: Icon(
                    _obscure ? Icons.visibility : Icons.visibility_off,
                  ),
                ),
              ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  onPressed: () => context.go('/auth/recovery'),
                  child: Text(l10n.forgotPassword),
                ),
              ),
              if (error != null) Text(error),
            ],
          ),
          footer: Column(
            children: [
              PrimaryButton(
                label: l10n.signIn,
                busy: state.busy,
                onPressed: _submit,
              ),
              if (const bool.fromEnvironment('GOOGLE_AUTH_ENABLED')) ...[
                const SizedBox(height: 12),
                SecondaryButton(
                  label: l10n.continueGoogle,
                  onPressed: () =>
                      context.read<SessionBloc>().requestGoogleSignIn(),
                ),
              ],
              TextButton(
                onPressed: () => context.go('/auth/register'),
                child: Text('${l10n.noAccount} ${l10n.createManagerAccount}'),
              ),
            ],
          ),
        );
      },
    );
  }
}
