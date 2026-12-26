import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/l10n.dart';

/// Employee-only branch deep link. Never opens a manager session.
class BranchLinkPage extends StatelessWidget {
  const BranchLinkPage({super.key, required this.token});

  final String? token;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AuroraScaffold(
      body: SystemStateView(
        kind: SystemStateKind.error,
        title: l10n.invalidLink,
        body: l10n.invalidBranchLink,
        actionLabel: l10n.backToHome,
        onAction: () => context.go('/'),
      ),
    );
  }
}
