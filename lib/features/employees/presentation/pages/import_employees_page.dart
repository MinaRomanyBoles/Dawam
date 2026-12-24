import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/network/app_failure.dart';
import '../../domain/employee_models.dart';
import '../../domain/employee_repository.dart';

class ImportEmployeesPage extends StatefulWidget {
  const ImportEmployeesPage({super.key, required this.companyId});
  final String companyId;

  @override
  State<ImportEmployeesPage> createState() => _ImportEmployeesPageState();
}

class _ImportEmployeesPageState extends State<ImportEmployeesPage> {
  ImportPreview? _preview;
  String? _error;
  bool _busy = false;

  Future<void> _pick() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['csv', 'xlsx', 'xls'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) {
      return;
    }
    final file = result.files.first;
    if (!mounted) return;
    setState(() => _busy = true);
    try {
      final preview = await context.read<EmployeeRepository>().previewImport(
        companyId: widget.companyId,
        fileName: file.name,
        bytes: file.bytes ?? const [],
      );
      if (!mounted) return;
      setState(() => _preview = preview);
    } on AppFailure catch (failure) {
      if (!mounted) return;
      setState(() => _error = failure.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _commit() async {
    final preview = _preview;
    if (preview == null || !preview.canCommit) {
      return;
    }
    setState(() => _busy = true);
    try {
      await context.read<EmployeeRepository>().commitImport(
        companyId: widget.companyId,
        previewId: preview.previewId,
      );
      if (mounted) {
        context.go('/manager/${widget.companyId}/employees');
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
    final preview = _preview;
    return AuroraScaffold(
      header: AuroraHeader(
        title: l10n.importTitle,
        onBack: () => context.go('/manager/${widget.companyId}/employees'),
      ),
      body: ListView(
        children: [
          PrimaryButton(label: l10n.chooseFile, busy: _busy, onPressed: _pick),
          if (preview != null) ...[
            const SizedBox(height: 16),
            Text('${l10n.validRows}: ${preview.validRows}'),
            Text('${l10n.invalidRows}: ${preview.errors.length}'),
            Text(l10n.noPartialImport),
            for (final error in preview.errors)
              ListTile(
                title: Text('${l10n.errorsToResolve} ${error.row}'),
                subtitle: Text(error.message),
              ),
          ],
          if (_error != null) Text(_error!),
        ],
      ),
      footer: PrimaryButton(
        label: preview == null || preview.canCommit
            ? l10n.confirmImport
            : l10n.confirmImportBlocked(preview.errors.length),
        onPressed: preview != null && preview.canCommit ? _commit : null,
      ),
    );
  }
}
