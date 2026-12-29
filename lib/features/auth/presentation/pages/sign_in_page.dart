import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/network/app_failure.dart';
import '../../domain/auth_repository.dart';
import '../bloc/session_bloc.dart';

class ManagerSignInPage extends StatefulWidget {
  const ManagerSignInPage({super.key});

  @override
  State<ManagerSignInPage> createState() => _ManagerSignInPageState();
}

class _ManagerSignInPageState extends State<ManagerSignInPage> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final identity = await context.read<AuthRepository>().signIn(
        email: _email.text.trim(),
        password: _password.text,
      );
      if (!mounted) return;
      context.read<SessionBloc>().add(SessionSignedIn(identity));
      context.go('/manager/companies');
    } on AppFailure catch (failure) {
      setState(
        () => _error = failure.kind == FailureKind.config
            ? context.l10n.configMissing
            : context.l10n.genericAuthError,
      );
    } catch (_) {
      setState(() => _error = context.l10n.genericAuthError);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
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
              icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
            ),
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              onPressed: () => context.go('/auth/recovery'),
              child: Text(l10n.forgotPassword),
            ),
          ),
          if (_error != null) Text(_error!),
        ],
      ),
      footer: Column(
        children: [
          PrimaryButton(label: l10n.signIn, busy: _busy, onPressed: _submit),
          if (const bool.fromEnvironment('GOOGLE_AUTH_ENABLED')) ...[
            const SizedBox(height: 12),
            SecondaryButton(
              label: l10n.continueGoogle,
              onPressed: () async {
                try {
                  context.read<SessionBloc>().expectCallback();
                  await context.read<AuthRepository>().signInWithGoogle();
                } on AppFailure catch (failure) {
                  setState(
                    () => _error = failure.kind == FailureKind.config
                        ? l10n.configMissing
                        : l10n.genericAuthError,
                  );
                }
              },
            ),
          ],
          TextButton(
            onPressed: () => context.go('/auth/register'),
            child: Text('${l10n.noAccount} ${l10n.createManagerAccount}'),
          ),
        ],
      ),
    );
  }
}
