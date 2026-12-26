import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/company_flow_coordinator.dart';
import '../../../../app/os_sheet_guard.dart';
import '../../../../core/design/aurora_tokens.dart';
import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/network/app_failure.dart';
import '../../../auth/presentation/bloc/session_bloc.dart';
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
  String? _selectedFileName;
  String? _error;
  bool _picking = false;
  bool _committing = false;
  int _requestSeq = 0;

  bool get _busy => _picking || _committing;

  Future<void> _pick() async {
    if (_busy) return;
    final coordinator = context.read<CompanyFlowCoordinator>();
    final sessionBloc = context.read<SessionBloc>();
    final startedGen = coordinator.generation;
    final seq = ++_requestSeq;

    // Immediately invalidate any previous preview so an earlier file can never
    // be committed if a new selection fails, times out, or is aborted.
    setState(() {
      _preview = null;
      _selectedFileName = null;
      _error = null;
      _picking = true;
    });

    try {
      final outcome = await OsSheetGuard.runWithSession(
        sessionBloc,
        () => FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: const ['csv', 'xlsx', 'xls'],
          withData: true,
        ),
      );
      if (!mounted ||
          seq != _requestSeq ||
          coordinator.acceptIfCurrent(
                companyId: widget.companyId,
                startedGeneration: startedGen,
                value: true,
              ) ==
              null) {
        return;
      }
      if (!outcome.completed) {
        return;
      }
      final result = outcome.value;
      if (result == null || result.files.isEmpty) {
        return;
      }
      final file = result.files.first;
      final bytes = file.bytes;
      if (bytes == null || bytes.isEmpty) {
        setState(() {
          _preview = null;
          _selectedFileName = file.name;
          _error = context.l10n.importFileReadError;
        });
        return;
      }
      setState(() {
        _preview = null;
        _selectedFileName = file.name;
        _error = null;
      });
      final preview = await context.read<EmployeeRepository>().previewImport(
        companyId: widget.companyId,
        fileName: file.name,
        bytes: bytes,
      );
      if (!mounted ||
          seq != _requestSeq ||
          coordinator.acceptIfCurrent(
                companyId: widget.companyId,
                startedGeneration: startedGen,
                value: true,
              ) ==
              null) {
        return;
      }
      setState(() {
        _preview = preview;
        _selectedFileName = preview.fileName;
        _error = null;
      });
    } on AppFailure catch (failure) {
      if (!mounted || seq != _requestSeq) return;
      if (coordinator.acceptIfCurrent(
            companyId: widget.companyId,
            startedGeneration: startedGen,
            value: true,
          ) ==
          null) {
        return;
      }
      setState(() {
        _preview = null;
        _error = failure.code == 'import_file_invalid'
            ? context.l10n.importFileReadError
            : failure.message;
      });
    } catch (_) {
      if (!mounted || seq != _requestSeq) return;
      if (coordinator.acceptIfCurrent(
            companyId: widget.companyId,
            startedGeneration: startedGen,
            value: true,
          ) ==
          null) {
        return;
      }
      setState(() {
        _preview = null;
        _error = context.l10n.importPreviewFailed;
      });
    } finally {
      if (mounted && seq == _requestSeq) {
        setState(() => _picking = false);
      }
    }
  }

  Future<void> _commit() async {
    if (_busy) return;
    final preview = _preview;
    if (preview == null || !preview.canCommit) {
      return;
    }
    final coordinator = context.read<CompanyFlowCoordinator>();
    final startedGen = coordinator.generation;
    final seq = _requestSeq;
    setState(() {
      _committing = true;
      _error = null;
    });
    try {
      await context.read<EmployeeRepository>().commitImport(
        companyId: widget.companyId,
        previewId: preview.previewId,
      );
      if (!mounted ||
          seq != _requestSeq ||
          coordinator.acceptIfCurrent(
                companyId: widget.companyId,
                startedGeneration: startedGen,
                value: true,
              ) ==
              null) {
        return;
      }
      context.go('/manager/${widget.companyId}/employees');
    } on AppFailure catch (failure) {
      if (!mounted || seq != _requestSeq) return;
      setState(() => _error = failure.message);
    } catch (_) {
      if (!mounted || seq != _requestSeq) return;
      setState(() => _error = context.l10n.importCommitFailed);
    } finally {
      if (mounted && seq == _requestSeq) {
        setState(() => _committing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final preview = _preview;
    final canConfirm = !_busy && preview != null && preview.canCommit;
    return AuroraScaffold(
      header: AuroraHeader(
        title: l10n.importTitle,
        onBack: () => context.go('/manager/${widget.companyId}/employees'),
      ),
      body: ListView(
        children: [
          PrimaryButton(
            label: l10n.chooseFile,
            busy: _picking,
            onPressed: _busy ? null : _pick,
          ),
          if (_selectedFileName != null) ...[
            const SizedBox(height: 12),
            Text(l10n.selectedFile(_selectedFileName!)),
          ],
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
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: AuroraTokens.error)),
          ],
        ],
      ),
      footer: PrimaryButton(
        label: preview == null || preview.canCommit
            ? l10n.confirmImport
            : l10n.confirmImportBlocked(preview.errors.length),
        busy: _committing,
        onPressed: canConfirm ? _commit : null,
      ),
    );
  }
}
