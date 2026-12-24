import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/network/app_failure.dart';
import '../../domain/organization_repository.dart';

class EditBranchPage extends StatefulWidget {
  const EditBranchPage({
    super.key,
    required this.companyId,
    required this.branchId,
  });

  final String companyId;
  final String branchId;

  @override
  State<EditBranchPage> createState() => _EditBranchPageState();
}

class _EditBranchPageState extends State<EditBranchPage> {
  final _name = TextEditingController();
  final _lat = TextEditingController();
  final _lng = TextEditingController();
  final _dept = TextEditingController();
  final _departments = <String>[];
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.branchId == 'new') {
      return;
    }
    context
        .read<OrganizationRepository>()
        .listBranches(widget.companyId)
        .then((branches) {
          if (!mounted) {
            return;
          }
          for (final branch in branches) {
            if (branch.id == widget.branchId) {
              setState(() {
                _name.text = branch.name;
                _lat.text = branch.latitude?.toString() ?? '';
                _lng.text = branch.longitude?.toString() ?? '';
                _departments
                  ..clear()
                  ..addAll(branch.departments);
              });
              break;
            }
          }
        })
        .catchError((Object error) {
          if (mounted) {
            setState(() => _error = error.toString());
          }
        });
  }

  @override
  void dispose() {
    _name.dispose();
    _lat.dispose();
    _lng.dispose();
    _dept.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      await context.read<OrganizationRepository>().saveBranch(
        companyId: widget.companyId,
        branchId: widget.branchId == 'new' ? null : widget.branchId,
        name: _name.text.trim(),
        latitude: double.tryParse(_lat.text.trim()),
        longitude: double.tryParse(_lng.text.trim()),
        departments: _departments,
      );
      if (mounted) {
        context.go('/manager/${widget.companyId}/org');
      }
    } on AppFailure catch (failure) {
      setState(() => _error = failure.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AuroraScaffold(
      header: AuroraHeader(
        title: l10n.editBranch,
        onBack: () => context.go('/manager/${widget.companyId}/org'),
      ),
      body: ListView(
        children: [
          AuroraField(label: l10n.branchName, controller: _name),
          const SizedBox(height: 16),
          Text(l10n.manualCoordinates),
          AuroraField(label: l10n.latitude, controller: _lat, ltr: true),
          const SizedBox(height: 12),
          AuroraField(label: l10n.longitude, controller: _lng, ltr: true),
          Text(l10n.manualCoordsHint),
          const SizedBox(height: 16),
          Text('${l10n.departments} (${l10n.optional})'),
          Wrap(
            spacing: 8,
            children: [
              for (final dept in _departments)
                InputChip(
                  label: Text(dept),
                  onDeleted: () => setState(() => _departments.remove(dept)),
                ),
            ],
          ),
          AuroraField(label: l10n.addDepartment, controller: _dept),
          TextButton(
            onPressed: () {
              if (_dept.text.trim().isEmpty) return;
              setState(() {
                _departments.add(_dept.text.trim());
                _dept.clear();
              });
            },
            child: Text(l10n.add),
          ),
          if (_error != null) Text(_error!),
        ],
      ),
      footer: PrimaryButton(
        label: l10n.saveBranch,
        busy: _busy,
        onPressed: _save,
      ),
    );
  }
}
