import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/l10n.dart';
import '../../domain/session_models.dart';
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
  String? _localError;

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
      setState(() => _localError = l10n.requiredField);
      return;
    }
    setState(() => _localError = null);
    final bloc = context.read<SessionBloc>();
    final pending = bloc.settleCommand();
    bloc.requestRegister(
      fullName: _name.text.trim(),
      email: _email.text.trim(),
      password: _password.text,
    );
    final next = await pending;
    if (!mounted) return;
    if (next.errorMessage == null &&
        next.status == AuthStatus.awaitingVerification) {
      context.go('/auth/verify');
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return BlocBuilder<SessionBloc, SessionState>(
      builder: (context, state) {
        final error =
            _localError ??
            (state.errorMessage == 'config_missing'
                ? l10n.configMissing
                : state.errorMessage == 'auth_failed'
                ? l10n.genericAuthError
                : null);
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
              if (error != null) Text(error),
            ],
          ),
          footer: Column(
            children: [
              PrimaryButton(
                label: l10n.createAccount,
                busy: state.busy,
                onPressed: _submit,
              ),
              TextButton(
                onPressed: () => context.go('/auth/sign-in'),
                child: Text('${l10n.alreadyHaveAccount} ${l10n.signIn}'),
              ),
            ],
          ),
        );
      },
    );
  }
}
