import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/design/manager_nav.dart';
import '../../../../core/l10n/failure_l10n.dart';
import '../../../../core/l10n/l10n.dart';
import '../../domain/employee_repository.dart';
import '../bloc/employees_cubit.dart';

class EmployeesPage extends StatefulWidget {
  const EmployeesPage({super.key, required this.companyId});
  final String companyId;

  @override
  State<EmployeesPage> createState() => _EmployeesPageState();
}

class _EmployeesPageState extends State<EmployeesPage> {
  String _query = '';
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
    )..list();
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
        title: l10n.employees,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: l10n.import,
              onPressed: () =>
                  context.go('/manager/${widget.companyId}/employees/import'),
              icon: const Icon(Icons.upload_file),
            ),
            IconButton(
              tooltip: l10n.addEmployee,
              onPressed: () =>
                  context.go('/manager/${widget.companyId}/employees/new'),
              icon: const Icon(Icons.person_add),
            ),
          ],
        ),
      ),
      bottomNavigationBar: ManagerNavBar(companyId: widget.companyId, index: 1),
      body: Column(
        children: [
          AuroraField(
            label: l10n.searchEmployees,
            onChanged: (value) {
              setState(() => _query = value);
              _cubit?.list(query: _query);
            },
          ),
          const SizedBox(height: 12),
          Expanded(
            child: BlocBuilder<EmployeesCubit, EmployeesState>(
              bloc: _cubit,
              builder: (context, snapshot) {
                if (snapshot.loading && snapshot.employees.isEmpty) {
                  return SystemStateView(
                    kind: SystemStateKind.loading,
                    title: l10n.loading,
                    body: l10n.employees,
                  );
                }
                if (snapshot.error != null) {
                  return SystemStateView(
                    kind: SystemStateKind.error,
                    title: l10n.errorTitle,
                    body: localizeFailure(context, snapshot.error),
                  );
                }
                final rows = snapshot.employees;
                if (rows.isEmpty) {
                  return SystemStateView(
                    kind: SystemStateKind.empty,
                    title: l10n.empty,
                    body: l10n.emptyEmployees,
                  );
                }
                return ListView.builder(
                  itemCount: rows.length,
                  itemBuilder: (context, index) {
                    final employee = rows[index];
                    return ListTile(
                      title: Text(employee.name),
                      subtitle: LtrText(employee.code),
                      trailing: Text(employee.todayState ?? employee.status),
                      onTap: () => context.go(
                        '/manager/${widget.companyId}/employees/${employee.id}',
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
