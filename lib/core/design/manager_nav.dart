import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../l10n/l10n.dart';
import 'aurora_widgets.dart';

class ManagerNavBar extends StatelessWidget {
  const ManagerNavBar({
    super.key,
    required this.companyId,
    required this.index,
  });

  final String companyId;
  final int index;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ManagerBottomNav(
      index: index,
      labels: [l10n.home, l10n.employees, l10n.reports, l10n.more],
      onSelect: (value) {
        switch (value) {
          case 0:
            context.go('/manager/$companyId');
          case 1:
            context.go('/manager/$companyId/employees');
          case 2:
            context.go('/manager/$companyId/reports');
          case 3:
            context.go('/manager/$companyId/more');
        }
      },
    );
  }
}
