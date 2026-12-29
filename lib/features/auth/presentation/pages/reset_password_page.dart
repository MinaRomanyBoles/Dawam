import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/network/app_failure.dart';
import '../../domain/auth_repository.dart';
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
  bool _busy = false;
  String? _error;
  bool _sent = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submitRequest() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      context.read<SessionBloc>().expectRecovery();
      await context.read<AuthRepository>().sendRecovery(_email.text.trim());
      setState(() => _sent = true);
    } on AppFailure catch (failure) {
      setState(
        () => _error = failure.kind == FailureKind.config
            ? context.l10n.configMissing
            : context.l10n.genericAuthError,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submitPassword() async {
    final l10n = context.l10n;
    if (_password.text.length < 8 || _password.text != _confirm.text) {
      setState(() => _error = l10n.requiredField);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.read<AuthRepository>().updatePassword(_password.text);
      if (!mounted) return;
      context.read<SessionBloc>().add(const SessionSignedOut());
      context.go('/auth/sign-in');
    } on AppFailure catch (failure) {
      setState(
        () => _error = failure.kind == FailureKind.config
            ? l10n.configMissing
            : l10n.genericAuthError,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final recovering =
        context.watch<SessionBloc>().state.status == AuthStatus.recovering;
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
          if (_error != null) Text(_error!),
        ],
      ),
      footer: Column(
        children: [
          PrimaryButton(
            label: recovering ? l10n.savePassword : l10n.sendResetLink,
            busy: _busy,
            onPressed: recovering ? _submitPassword : _submitRequest,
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
