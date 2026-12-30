import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/failure_l10n.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../reviews/domain/review_repository.dart';
import '../../domain/employee_repository.dart';
import '../bloc/employees_cubit.dart';

class EmployeeProfilePage extends StatefulWidget {
  const EmployeeProfilePage({
    super.key,
    required this.companyId,
    required this.employeeId,
  });

  final String companyId;
  final String employeeId;

  @override
  State<EmployeeProfilePage> createState() => _EmployeeProfilePageState();
}

class _EmployeeProfilePageState extends State<EmployeeProfilePage> {
  EmployeesCubit? _cubit;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_cubit != null) {
      return;
    }
    _cubit = EmployeesCubit(
      repository: context.read<EmployeeRepository>(),
      companyId: widget.companyId,
      reviewRepository: context.read<ReviewRepository>(),
    )..loadProfile(widget.employeeId);
  }

  @override
  void dispose() {
    _cubit?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AuroraScaffold(
      header: AuroraHeader(
        title: l10n.employeeProfile,
        onBack: () => context.go('/manager/${widget.companyId}/employees'),
      ),
      body: BlocBuilder<EmployeesCubit, EmployeesState>(
        bloc: _cubit,
        builder: (context, snapshot) {
          if (snapshot.loading && snapshot.employee == null) {
            return SystemStateView(
              kind: SystemStateKind.loading,
              title: l10n.loading,
              body: l10n.employeeProfile,
            );
          }
          if (snapshot.error != null || snapshot.employee == null) {
            return SystemStateView(
              kind: SystemStateKind.error,
              title: l10n.errorTitle,
              body: localizeFailure(context, snapshot.error),
            );
          }
          final employee = snapshot.employee!;
          return ListView(
            children: [
              Text(
                employee.name,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              LtrText(employee.code),
              Text(employee.branchName),
              const SizedBox(height: 16),
              GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l10n.currentMonthSummary),
                    Text(l10n.recorded),
                    LtrText(
                      l10n.hoursMinutes(
                        snapshot.recordedMinutes ~/ 60,
                        snapshot.recordedMinutes % 60,
                      ),
                    ),
                    Text(l10n.present),
                    Text('${snapshot.presentDays}'),
                    Text(l10n.late),
                    LtrText(l10n.minutesOnly(snapshot.lateMinutes)),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Text(l10n.employeeActions),
              ListTile(
                title: Text(l10n.transferBranch),
                onTap: () => context.go(
                  '/manager/${widget.companyId}/employees/${widget.employeeId}/manage',
                ),
              ),
              Text(l10n.historyMovements),
              for (final punch in snapshot.history)
                ListTile(
                  title: Text(punch.targetAction),
                  subtitle: LtrText(
                    '${punch.shiftLabel} ${punch.checkInHm}${punch.checkOutHm ?? ''}',
                  ),
                  onTap: () => context.go(
                    '/manager/${widget.companyId}/punches/${punch.punchId}',
                  ),
                ),
              ListTile(
                title: Text(l10n.addMovement),
                onTap: () => context.go(
                  '/manager/${widget.companyId}/employees/${widget.employeeId}/movements/new',
                ),
              ),
              ListTile(
                title: Text(l10n.correctRecord),
                onTap: () => context.go('/manager/${widget.companyId}/alerts'),
              ),
              ListTile(
                title: Text(l10n.resetPin),
                onTap: () => context.go(
                  '/manager/${widget.companyId}/employees/${widget.employeeId}/manage',
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
