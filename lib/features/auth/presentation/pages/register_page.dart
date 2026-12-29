import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/network/app_failure.dart';
import '../../domain/auth_repository.dart';
import '../bloc/session_bloc.dart';

class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key});

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final l10n = context.l10n;
    if (_name.text.trim().isEmpty ||
        !_email.text.contains('@') ||
        _password.text.length < 8) {
      setState(() => _error = l10n.requiredField);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.read<AuthRepository>().register(
        fullName: _name.text.trim(),
        email: _email.text.trim(),
        password: _password.text,
      );
      if (!mounted) return;
      context.read<SessionBloc>().expectCallback();
      context.read<SessionBloc>().add(
        SessionVerificationPending(_email.text.trim()),
      );
      context.go('/auth/verify');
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
    return AuroraScaffold(
      header: AuroraHeader(
        title: l10n.createManagerAccount,
        onBack: () => context.go('/auth/sign-in'),
      ),
      body: ListView(
        children: [
          Text(l10n.registerSubtitle),
          const SizedBox(height: 16),
          AuroraField(label: l10n.fullName, controller: _name),
          const SizedBox(height: 16),
          AuroraField(
            label: l10n.email,
            controller: _email,
            hint: 'name@example.com',
            ltr: true,
          ),
          const SizedBox(height: 16),
          AuroraField(
            label: l10n.password,
            controller: _password,
            obscure: true,
          ),
          if (_error != null) Text(_error!),
        ],
      ),
      footer: Column(
        children: [
          PrimaryButton(
            label: l10n.createAccount,
            busy: _busy,
            onPressed: _submit,
          ),
          TextButton(
            onPressed: () => context.go('/auth/sign-in'),
            child: Text('${l10n.alreadyHaveAccount} ${l10n.signIn}'),
          ),
        ],
      ),
    );
  }
}
