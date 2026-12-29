import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/l10n.dart';
import '../../domain/session_models.dart';
import '../bloc/session_bloc.dart';

class ResetPasswordPage extends StatefulWidget {
  const ResetPasswordPage({super.key});

  @override
  State<ResetPasswordPage> createState() => _ResetPasswordPageState();
}

class _ResetPasswordPageState extends State<ResetPasswordPage> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  String? _localError;
  bool _sent = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submitRequest() async {
    setState(() => _localError = null);
    final bloc = context.read<SessionBloc>();
    final pending = bloc.settleCommand();
    bloc.requestRecovery(_email.text.trim());
    final next = await pending;
    if (!mounted) return;
    if (next.errorMessage == null) {
      setState(() => _sent = true);
    }
  }

  Future<void> _submitPassword() async {
    final l10n = context.l10n;
    if (_password.text.length < 8 || _password.text != _confirm.text) {
      setState(() => _localError = l10n.requiredField);
      return;
    }
    setState(() => _localError = null);
    final bloc = context.read<SessionBloc>();
    final pending = bloc.settleCommand();
    bloc.requestPasswordUpdate(_password.text, signOutAfterSuccess: true);
    final next = await pending;
    if (!mounted) return;
    if (next.errorMessage == null &&
        next.status == AuthStatus.unauthenticated) {
      context.go('/auth/sign-in');
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return BlocBuilder<SessionBloc, SessionState>(
      builder: (context, state) {
        final recovering = state.status == AuthStatus.recovering;
        final error =
            _localError ??
            (state.errorMessage == 'config_missing'
                ? l10n.configMissing
                : state.errorMessage == 'auth_failed'
                ? l10n.genericAuthError
                : null);
        return AuroraScaffold(
          header: AuroraHeader(
            title: recovering ? l10n.newPassword : l10n.resetPassword,
            onBack: () => context.go('/auth/sign-in'),
          ),
          body: ListView(
            children: [
              Text(
                recovering ? l10n.newPassword : l10n.forgotPassword,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              Text(recovering ? l10n.newPasswordBody : l10n.resetPasswordBody),
              const SizedBox(height: 16),
              if (recovering) ...[
                AuroraField(
                  label: l10n.newPassword,
                  controller: _password,
                  obscure: true,
                ),
                const SizedBox(height: 12),
                AuroraField(
                  label: l10n.confirmPassword,
                  controller: _confirm,
                  obscure: true,
                ),
              ] else
                AuroraField(
                  label: l10n.email,
                  controller: _email,
                  hint: 'name@example.com',
                  ltr: true,
                ),
              if (_sent && !recovering)
                Text(l10n.verifyEmailBody(_email.text.trim())),
              if (error != null) Text(error),
            ],
          ),
          footer: Column(
            children: [
              PrimaryButton(
                label: recovering ? l10n.savePassword : l10n.sendResetLink,
                busy: state.busy,
                onPressed: recovering ? _submitPassword : _submitRequest,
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
