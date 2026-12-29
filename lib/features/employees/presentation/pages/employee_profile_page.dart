import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/failure_l10n.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../reviews/domain/review_models.dart';
import '../../../reviews/domain/review_repository.dart';
import '../../domain/employee_models.dart';
import '../../domain/employee_repository.dart';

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
  late Future<_ProfileData> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_ProfileData> _load() async {
    final employees = context.read<EmployeeRepository>();
    final reviews = context.read<ReviewRepository>();
    final employee = await employees.getById(
      widget.companyId,
      widget.employeeId,
    );
    final summary = await reviews.monthSummary(
      widget.companyId,
      widget.employeeId,
    );
    final history = await reviews.listHistory(
      widget.companyId,
      widget.employeeId,
    );
    return _ProfileData(
      employee,
      summary.recordedMinutes,
      summary.presentDays,
      summary.lateMinutes,
      history,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AuroraScaffold(
      header: AuroraHeader(
        title: l10n.employeeProfile,
        onBack: () => context.go('/manager/${widget.companyId}/employees'),
      ),
      body: FutureBuilder<_ProfileData>(
        future: _future,
        builder: (context, snapshot) {
          if (!snapshot.hasData && !snapshot.hasError) {
            return SystemStateView(
              kind: SystemStateKind.loading,
              title: l10n.loading,
              body: l10n.employeeProfile,
            );
          }
          if (snapshot.hasError) {
            return SystemStateView(
              kind: SystemStateKind.error,
              title: l10n.errorTitle,
              body: localizeFailure(context, snapshot.error),
            );
          }
          final data = snapshot.data!;
          return ListView(
            children: [
              Text(
                data.employee.name,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              LtrText(data.employee.code),
              Text(data.employee.branchName),
              const SizedBox(height: 16),
              GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l10n.currentMonthSummary),
                    Text(l10n.recorded),
                    LtrText(
                      l10n.hoursMinutes(
                        data.recordedMinutes ~/ 60,
                        data.recordedMinutes % 60,
                      ),
                    ),
                    Text(l10n.present),
                    Text('${data.presentDays}'),
                    Text(l10n.late),
                    LtrText(l10n.minutesOnly(data.lateMinutes)),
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
              for (final punch in data.history)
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

class _ProfileData {
  _ProfileData(
    this.employee,
    this.recordedMinutes,
    this.presentDays,
    this.lateMinutes,
    this.history,
  );
  final EmployeeSummary employee;
  final int recordedMinutes;
  final int presentDays;
  final int lateMinutes;
  final List<ReviewDetail> history;
}
