import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/l10n.dart';
import '../bloc/session_bloc.dart';

class AuthCallbackPage extends StatefulWidget {
  const AuthCallbackPage({
    super.key,
    required this.uri,
    required this.recovery,
  });

  final Uri uri;
  final bool recovery;

  @override
  State<AuthCallbackPage> createState() => _AuthCallbackPageState();
}

class _AuthCallbackPageState extends State<AuthCallbackPage> {
  @override
  void initState() {
    super.initState();
    context.read<SessionBloc>().add(SessionLinkReceived(widget.uri));
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<SessionBloc, SessionState>(
      listener: (context, state) {
        if (state.status.name == 'authenticated') {
          context.go('/manager/companies');
        } else if (state.status.name == 'awaitingVerification') {
          context.go('/auth/verify');
        } else if (state.status.name == 'recovering') {
          context.go('/auth/recovery');
        }
      },
      child: AuroraScaffold(
        body: SystemStateView(
          kind: SystemStateKind.loading,
          title: context.l10n.loading,
          body: widget.recovery
              ? context.l10n.resetPassword
              : context.l10n.signInTitle,
        ),
      ),
    );
  }
}
