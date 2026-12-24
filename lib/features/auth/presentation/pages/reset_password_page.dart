import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/network/app_failure.dart';
import '../../domain/auth_repository.dart';

class ResetPasswordPage extends StatefulWidget {
  const ResetPasswordPage({super.key});

  @override
  State<ResetPasswordPage> createState() => _ResetPasswordPageState();
}

class _ResetPasswordPageState extends State<ResetPasswordPage> {
  final _email = TextEditingController();
  bool _busy = false;
  String? _error;
  bool _sent = false;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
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

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AuroraScaffold(
      header: AuroraHeader(
        title: l10n.resetPassword,
        onBack: () => context.go('/auth/sign-in'),
      ),
      body: ListView(
        children: [
          Text(
            l10n.forgotPassword,
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          Text(l10n.resetPasswordBody),
          const SizedBox(height: 16),
          AuroraField(
            label: l10n.email,
            controller: _email,
            hint: 'name@example.com',
            ltr: true,
          ),
          if (_sent) Text(l10n.verifyEmailBody(_email.text.trim())),
          if (_error != null) Text(_error!),
        ],
      ),
      footer: Column(
        children: [
          PrimaryButton(
            label: l10n.sendResetLink,
            busy: _busy,
            onPressed: _submit,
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
